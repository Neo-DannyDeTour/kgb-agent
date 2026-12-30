# gdlint: ignore = max-file-lines
## Interactive video timeline editor with marker drag, wheel zoom/pan, analytics, and JSONL export.
class_name BeatTimelineEditor
extends VBoxContainer

## Timeline colors, canvas padding, zoom bounds, inspector path prefix, and UI feedback helper.
const COLOR_ACCENT: Color = Color(0.302, 0.545, 1.0, 1.0)
const COLOR_MARKER: Color = Color(0.55, 0.72, 0.92, 0.85)
const COLOR_PLAYHEAD: Color = Color(0.95, 0.35, 0.35, 1.0)
const TRACK_PAD_X: float = 14.0
const MIN_ZOOM: float = 1.0
const MAX_ZOOM: float = 40.0
const INSPECTOR_PATH: String = "MainSplit/RightEditorPane/InspectorPanel/InspectorVBox/"
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")
const TextEditFocusHelperCls = preload("res://scripts/ui/text_edit_focus_helper.gd")

## Centralized URL and local media launcher preload.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Shared focus lifecycle helper preload for modal focus management.
const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Active video ID currently loaded in the timeline editor.
var _current_video_id: String = ""

## Mutable breakdown dictionary for the active video.
var _breakdown: Dictionary = {}

## Currently selected entry index within `_breakdown["entries"]`.
var _selected_idx: int = -1

## Entry index currently being dragged horizontally (`-1` if none).
var _dragging_idx: int = -1

## Last known playback position in seconds for the playhead indicator.
var _playhead_sec: float = 0.0

## Current horizontal timeline zoom multiplier (`1.0..40.0`).
var _zoom_level: float = 1.0

## Visible window start timestamp in seconds when zoomed in.
var _view_start_sec: float = 0.0

## True while middle/right mouse button is panning the timeline window.
var _panning_active: bool = false

## Last mouse X coordinate during timeline panning.
var _pan_last_x: float = 0.0

## Guard flag preventing UI signal recursion while updating inspector/pan widgets.
var _updating_ui: bool = false

## Cached local video path or missing filename for localized status label refresh.
var _video_status_path: String = ""

## True when the active breakdown has a local video file on disk.
var _video_is_local: bool = false

## True after a user action has replaced the initial Ready status text.
var _has_custom_status: bool = false

## Cached effective timeline duration in seconds to avoid O(E) scans during drag/draw.
var _cached_duration_sec: float = 60.0

## Last rounded playhead X pixel coordinate drawn on `_playhead_overlay`.
var _last_playhead_px: int = -1

## True once beat picker and breakdowns list have been initialized on first view.
var _data_initialized: bool = false

## True when language changed while hidden and localization must flush on next visibility.
var _localization_dirty: bool = false

## Diagnostic counters for regression tests verifying deferred localization and title refreshes.
var _localization_flush_count: int = 0
var _title_refresh_count: int = 0

## True while a background breakdown video file copy is running.
var _is_linking_video: bool = false

## Active WorkerThreadPool task ID for an in-progress breakdown video copy (`-1` if none).
var _link_video_task_id: int = -1

## Localized breakdown selector label.
@onready var _breakdown_label: Label = $TopToolbar/BreakdownLabel

## Dropdown selecting built-in or custom video breakdowns.
@onready var _breakdown_option: OptionButton = $TopToolbar/BreakdownOption

## Button opening the New Video Breakdown dialog.
@onready var _new_btn: Button = $TopToolbar/NewBreakdownBtn

## Button saving current breakdown to `user://breakdowns/`.
@onready var _save_btn: Button = $TopToolbar/SaveBtn

## Button resetting a built-in breakdown back to its bundled default.
@onready var _reset_btn: Button = $TopToolbar/ResetBtn

## Button exporting the active breakdown to Markdown.
@onready var _export_md_btn: Button = $TopToolbar/ExportMdBtn

## Button exporting all breakdowns to a JSONL training dataset.
@onready var _export_jsonl_btn: Button = $TopToolbar/ExportJsonlBtn

## Button opening the current YouTube URL at the selected entry's timestamp.
@onready var _youtube_btn: Button = $TopToolbar/YouTubeBtn

## Button opening a file picker to link a local walkthrough video.
@onready var _link_video_btn: Button = $TopToolbar/LinkVideoBtn

## Localized pacing analytics header label.
@onready var _analytics_title_label: Label = (
	$AnalyticsPanel/AnalyticsVBox/StatsRow/AnalyticsTitleLabel
)

## Label displaying total beats count in analytics bar.
@onready var _total_beats_label: Label = $AnalyticsPanel/AnalyticsVBox/StatsRow/TotalBeatsLabel

## Label displaying unique beats out of 55 in analytics bar.
@onready var _unique_beats_label: Label = $AnalyticsPanel/AnalyticsVBox/StatsRow/UniqueBeatsLabel

## Label displaying average seconds per beat in analytics bar.
@onready var _avg_pacing_label: Label = $AnalyticsPanel/AnalyticsVBox/StatsRow/AvgPacingLabel

## Label showing active video source status (local MP4 vs missing local file).
@onready var _video_info_label: Label = $AnalyticsPanel/AnalyticsVBox/StatsRow/VideoSourceInfoLabel

## Horizontal container holding top beat frequency histogram bars.
@onready var _histogram_row: HBoxContainer = $AnalyticsPanel/AnalyticsVBox/HistogramRow

## Embedded [VideoClipPlayer] for full-video playback.
@onready var _video_player: VideoClipPlayer = $MainSplit/LeftVideoPane/VideoClipPlayer

## Custom-drawn interactive timeline bar with draggable beat markers.
@onready var _timeline_canvas: Control = $MainSplit/LeftVideoPane/TimelinePanel/TimelineCanvas

## Overlay control drawing only the vertical playhead cursor so markers do not repaint on tick.
@onready var _playhead_overlay: Control = (
	$MainSplit/LeftVideoPane/TimelinePanel/TimelineCanvas/PlayheadOverlay
)

## Horizontal scrollbar panning the zoomed timeline window.
@onready var _pan_bar: HScrollBar = $MainSplit/LeftVideoPane/TimelinePanBar

## Button inserting a new beat entry at current video playhead time.
@onready var _add_at_playhead_btn: Button = (
	$MainSplit/LeftVideoPane/TimelineActions/AddAtPlayheadBtn
)

## Label displaying current timeline zoom factor.
@onready var _zoom_label: Label = $MainSplit/LeftVideoPane/TimelineActions/ZoomLabel

## Button resetting timeline zoom to `1.0x`.
@onready var _reset_zoom_btn: Button = $MainSplit/LeftVideoPane/TimelineActions/ResetZoomBtn

## Label showing info about the currently selected timeline marker.
@onready var _selected_marker_label: Label = (
	$MainSplit/LeftVideoPane/TimelineActions/SelectedMarkerLabel
)

## Scrollable list of breakdown entries on the right side.
@onready var _entries_list: ItemList = $MainSplit/RightEditorPane/EntriesList

## Inspector section header and time/label/tag editor controls.
@onready var _inspector_header: Label = get_node(INSPECTOR_PATH + "InspectorHeader")
@onready var _start_lbl: Label = get_node(INSPECTOR_PATH + "TimeRow/StartLbl")
@onready var _start_spin: SpinBox = get_node(INSPECTOR_PATH + "TimeRow/StartSecSpin")
@onready var _end_lbl: Label = get_node(INSPECTOR_PATH + "TimeRow/EndLbl")
@onready var _end_spin: SpinBox = get_node(INSPECTOR_PATH + "TimeRow/EndSecSpin")
@onready var _seek_entry_btn: Button = get_node(INSPECTOR_PATH + "TimeRow/SeekEntryBtn")
@onready var _delete_entry_btn: Button = get_node(INSPECTOR_PATH + "TimeRow/DeleteEntryBtn")
@onready var _title_lbl: Label = get_node(INSPECTOR_PATH + "LabelRow/TitleLbl")
@onready var _entry_label_edit: LineEdit = get_node(INSPECTOR_PATH + "LabelRow/EntryLabelEdit")
@onready var _combo_lbl: Label = get_node(INSPECTOR_PATH + "ComboRow/ComboLbl")
@onready var _beat_picker_option: OptionButton = get_node(
	INSPECTOR_PATH + "ComboRow/BeatPickerOption"
)
@onready var _add_tag_btn: Button = get_node(INSPECTOR_PATH + "ComboRow/AddTagBtn")
@onready var _clear_tags_btn: Button = get_node(INSPECTOR_PATH + "ComboRow/ClearTagsBtn")
@onready var _active_tags_label: Label = get_node(INSPECTOR_PATH + "ActiveTagsLabel")
@onready var _notes_edit: TextEdit = get_node(INSPECTOR_PATH + "NotesEdit")

## Footer status label for save/export feedback.
@onready var _status_label: Label = $StatusLabel

## Dialog for creating a new custom video breakdown.
@onready var _new_dialog: ConfirmationDialog = $NewBreakdownDialog
@onready var _dlg_id_edit: LineEdit = $NewBreakdownDialog/DialogVBox/IdEdit
@onready var _dlg_title_edit: LineEdit = $NewBreakdownDialog/DialogVBox/TitleEdit
@onready var _dlg_author_edit: LineEdit = $NewBreakdownDialog/DialogVBox/AuthorEdit
@onready var _dlg_url_edit: LineEdit = $NewBreakdownDialog/DialogVBox/UrlEdit
@onready var _dlg_local_edit: LineEdit = $NewBreakdownDialog/DialogVBox/LocalFileEdit
@onready var _dlg_duration_spin: SpinBox = $NewBreakdownDialog/DialogVBox/DurationSpin

## File dialog for linking a local MP4/WebM walkthrough video to the active breakdown.
@onready var _link_video_dialog: FileDialog = $LinkVideoDialog

## Connects UI controls, populates breakdowns, and disables idle process loops.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()

	_breakdown_option.item_selected.connect(_on_breakdown_selected)
	ThemeBuilder.bind_option_tooltip(_breakdown_option)
	ThemeBuilder.bind_option_tooltip(_beat_picker_option)
	_new_btn.pressed.connect(_on_new_breakdown_pressed)
	_save_btn.pressed.connect(_on_save_pressed)
	_reset_btn.pressed.connect(_on_reset_pressed)
	_export_md_btn.pressed.connect(_on_export_md_pressed)
	_export_jsonl_btn.pressed.connect(_on_export_jsonl_pressed)
	_youtube_btn.pressed.connect(_on_youtube_pressed)
	_link_video_btn.pressed.connect(_on_link_video_pressed)
	_link_video_dialog.file_selected.connect(_on_link_video_selected)
	_add_at_playhead_btn.pressed.connect(_on_add_at_playhead_pressed)
	_reset_zoom_btn.pressed.connect(_on_reset_zoom_pressed)
	_pan_bar.value_changed.connect(_on_pan_bar_changed)
	_entries_list.item_selected.connect(_on_entry_selected)
	_entries_list.item_activated.connect(_on_entry_activated)
	_start_spin.value_changed.connect(_on_start_sec_changed)
	_end_spin.value_changed.connect(_on_end_sec_changed)
	_seek_entry_btn.pressed.connect(_on_seek_entry_pressed)
	_delete_entry_btn.pressed.connect(_on_delete_entry_pressed)
	_entry_label_edit.text_changed.connect(_on_entry_label_changed)
	_add_tag_btn.pressed.connect(_on_add_tag_pressed)
	_clear_tags_btn.pressed.connect(_on_clear_tags_pressed)
	_notes_edit.text_changed.connect(_on_notes_changed)
	TextEditFocusHelperCls.install_tab_traversal(_notes_edit)
	_new_dialog.confirmed.connect(_on_new_dialog_confirmed)
	FocusLifecycleCls.register_dialog_line_edits(
		_new_dialog,
		[_dlg_id_edit, _dlg_title_edit, _dlg_author_edit, _dlg_url_edit, _dlg_local_edit]
	)

	_timeline_canvas.focus_mode = Control.FOCUS_ALL
	_timeline_canvas.focus_entered.connect(_timeline_canvas.queue_redraw)
	_timeline_canvas.focus_exited.connect(_timeline_canvas.queue_redraw)
	_timeline_canvas.draw.connect(_on_timeline_draw)
	_timeline_canvas.gui_input.connect(_on_timeline_gui_input)
	_playhead_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_playhead_overlay.draw.connect(_on_playhead_draw)
	_video_player.playback_position_changed.connect(_on_video_position_changed)
	Events.language_changed.connect(_on_language_changed)
	visibility_changed.connect(_on_visibility_changed)

	_video_player.set_allow_custom_drop(false)
	_apply_localization()


## Populates beat picker and breakdowns list once when the Timeline sub-view is first opened.
func ensure_initialized() -> void:
	if _data_initialized:
		return
	_data_initialized = true
	if _localization_dirty:
		_localization_dirty = false
		_apply_localization()
	_populate_beat_picker()
	refresh_breakdowns_list()

## Disconnects global [Events] signals and reaps any active video copy task on exit tree.
func _exit_tree() -> void:
	if _link_video_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_link_video_task_id)
		_link_video_task_id = -1
	_is_linking_video = false
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)

## Reloads available breakdown IDs and loads the active or default breakdown.
func refresh_breakdowns_list(prefer_id: String = "") -> void:
	_breakdown_option.clear()
	var items: Array[Dictionary] = DataStore.list_breakdown_metadata()
	if items.is_empty():
		_breakdown_option.add_item(Loc.t("no_breakdowns"), 0)
		_breakdown_option.disabled = true
		ThemeBuilder.sync_option_tooltip(_breakdown_option)
		return
	_breakdown_option.disabled = false
	var ids: Array[String] = []
	for meta: Dictionary in items:
		ids.append(str(meta.get("video_id", "")))
	var target_id: String = prefer_id if not prefer_id.is_empty() else _current_video_id
	if target_id.is_empty() or not ids.has(target_id):
		target_id = "hl2_ep2" if ids.has("hl2_ep2") else ids[0]

	var select_idx: int = 0
	for i: int in range(items.size()):
		var meta: Dictionary = items[i]
		var vid_id: String = ids[i]
		var title_str: String = _get_loc_field(meta, "title", vid_id)
		_breakdown_option.add_item("%s (%s)" % [vid_id, title_str], i)
		_breakdown_option.set_item_metadata(i, vid_id)
		if vid_id == target_id:
			select_idx = i
	_breakdown_option.select(select_idx)
	ThemeBuilder.sync_option_tooltip(_breakdown_option)
	_load_breakdown_by_id(target_id)

## Refreshes breakdown dropdown titles for the active locale without reloading the active video.
func _refresh_breakdown_option_titles() -> void:
	_title_refresh_count += 1
	for i: int in range(_breakdown_option.item_count):
		var vid_id: String = str(_breakdown_option.get_item_metadata(i))
		if vid_id.is_empty():
			continue
		var meta: Dictionary = (
			_breakdown if vid_id == _current_video_id else DataStore.get_breakdown_metadata(vid_id)
		)
		var title_str: String = _get_loc_field(meta, "title", vid_id)
		_breakdown_option.set_item_text(i, "%s (%s)" % [vid_id, title_str])
	ThemeBuilder.sync_option_tooltip(_breakdown_option)

## Resolves a localized string field (`<base>_ru` in RU mode, `<base>` in EN) with safe fallback.
func _get_loc_field(dict: Dictionary, base_key: String, fallback: String = "") -> String:
	var ru_key: String = "%s_ru" % base_key
	if DataStore.language == "ru":
		var ru_val: String = str(dict.get(ru_key, ""))
		if not ru_val.is_empty():
			return ru_val
	var en_val: String = str(dict.get(base_key, ""))
	if not en_val.is_empty():
		return en_val
	var alt_ru: String = str(dict.get(ru_key, ""))
	return alt_ru if not alt_ru.is_empty() else fallback

## Writes a user-edited field to the active locale key while keeping legacy user files compatible.
func _set_loc_field(dict: Dictionary, base_key: String, new_text: String) -> void:
	if DataStore.language == "ru":
		dict["%s_ru" % base_key] = new_text
		if not dict.has(base_key) or str(dict.get(base_key, "")).is_empty():
			dict[base_key] = new_text
	else:
		dict[base_key] = new_text

## Verifies required child node references.
func _verify_invariants() -> void:
	assert(_breakdown_option != null)
	assert(_video_player != null)
	assert(_timeline_canvas != null)
	assert(_playhead_overlay != null)
	assert(_pan_bar != null)
	assert(_entries_list != null)
	assert(_start_spin != null)
	assert(_end_spin != null)
	assert(_beat_picker_option != null)
	assert(_new_dialog != null)
	assert(_link_video_btn != null)
	assert(_link_video_dialog != null)

## Applies localized EN/RU labels across the timeline editor, inspector, and dialogs.
func _apply_localization() -> void:
	_breakdown_label.text = Loc.t("breakdown_lbl")
	_new_btn.text = Loc.t("new_breakdown_btn")
	_save_btn.text = Loc.t("save_btn")
	_reset_btn.text = Loc.t("reset_btn")
	_export_md_btn.text = Loc.t("export_md_btn")
	_export_jsonl_btn.text = Loc.t("export_jsonl_btn")
	_youtube_btn.text = Loc.t("yt_at_time_btn")
	_link_video_btn.text = Loc.t("link_local_video_btn")
	_link_video_dialog.title = Loc.t("link_video_dialog_title")
	_link_video_dialog.ok_button_text = Loc.t("link_video_ok_btn")
	_sync_youtube_button()
	_analytics_title_label.text = Loc.t("pacing_analytics_hdr")
	_add_at_playhead_btn.text = Loc.t("add_at_playhead_btn")
	_reset_zoom_btn.text = Loc.t("reset_zoom_btn")
	_zoom_label.text = "%s %.1fx" % [Loc.t("zoom_lbl"), _zoom_level]
	_inspector_header.text = Loc.t("entry_editor_hdr")
	_start_lbl.text = Loc.t("start_sec_lbl")
	_end_lbl.text = Loc.t("end_sec_lbl")
	_seek_entry_btn.text = Loc.t("seek_btn")
	_delete_entry_btn.text = Loc.t("delete_btn")
	_title_lbl.text = Loc.t("label_lbl")
	_entry_label_edit.placeholder_text = Loc.t("entry_label_ph")
	_combo_lbl.text = Loc.t("beats_count_lbl")
	_add_tag_btn.text = Loc.t("add_tag_btn")
	_clear_tags_btn.text = Loc.t("clear_btn")
	_notes_edit.placeholder_text = Loc.t("entry_notes_ph")
	if not _has_custom_status:
		ThemeBuilder.configure_clipped_label(_status_label, Loc.t("status_ready"))
	_new_dialog.title = Loc.t("new_breakdown_title")
	_dlg_id_edit.placeholder_text = Loc.t("bd_id_ph")
	_dlg_title_edit.placeholder_text = Loc.t("bd_title_ph")
	_dlg_author_edit.placeholder_text = Loc.t("bd_author_ph")
	_dlg_url_edit.placeholder_text = Loc.t("bd_url_ph")
	_dlg_local_edit.placeholder_text = Loc.t("bd_local_ph")
	_dlg_duration_spin.prefix = Loc.t("bd_duration_prefix")
	_refresh_video_info_label()

## Refreshes the video source status label in the analytics header.
func _refresh_video_info_label() -> void:
	if _video_status_path.is_empty():
		return
	if _video_is_local:
		ThemeBuilder.configure_clipped_label(
			_video_info_label, Loc.t("full_video_fmt") % _video_status_path
		)
	else:
		ThemeBuilder.configure_clipped_label(
			_video_info_label, Loc.t("video_not_local_fmt") % _video_status_path
		)

## Populates the 55-beat dropdown used to tag breakdown entries.
func _populate_beat_picker() -> void:
	_beat_picker_option.clear()
	for beat_id: int in range(1, 56):
		_beat_picker_option.add_item("#%d %s" % [beat_id, DataStore.get_beat_title(beat_id)], beat_id)
	ThemeBuilder.sync_option_tooltip(_beat_picker_option)

## Loads a breakdown dictionary by video ID and refreshes video + timeline + analytics.
func _load_breakdown_by_id(video_id: String) -> void:
	_current_video_id = video_id
	_breakdown = DataStore.load_breakdown(video_id)
	_recompute_timeline_duration()
	_selected_idx = 0 if not _get_entries().is_empty() else -1
	_playhead_sec = 0.0
	_zoom_level = 1.0
	_view_start_sec = 0.0
	_load_video_for_breakdown()
	_refresh_entries_list()
	_refresh_analytics()
	_sync_zoom_controls()
	_sync_inspector_from_selected()
	_timeline_canvas.queue_redraw()

## Synchronizes `_youtube_btn` enabled state and tooltip with the active breakdown URL.
func _sync_youtube_button() -> void:
	var base_url: String = str(_breakdown.get("url", "")).strip_edges()
	var has_url: bool = not base_url.is_empty()
	_youtube_btn.disabled = not has_url
	_youtube_btn.tooltip_text = base_url if has_url else Loc.t("no_yt_url")

## Loads ONLY the breakdown's own local full video (clears player cleanly if absent).
func _load_video_for_breakdown() -> void:
	var raw_local: String = str(_breakdown.get("local_filename", "")).strip_edges()
	var local_name: String = DataStore.sanitize_video_filename(raw_local)
	if raw_local.is_empty():
		if _current_video_id == "hl2_ep1":
			local_name = "hl2_ep1_full.mp4"
		elif _current_video_id == "hl2_ep2":
			local_name = "hl2_ep2_full.mp4"
	var author: String = str(_breakdown.get("author", ""))
	var title: String = _get_loc_field(_breakdown, "title", _current_video_id)
	var url: String = str(_breakdown.get("url", "")).strip_edges()
	_sync_youtube_button()

	var user_video_path: String = ""
	if not local_name.is_empty():
		var candidate: String = "user://videos/" + local_name
		if FileAccess.file_exists(candidate):
			user_video_path = candidate

	if not user_video_path.is_empty():
		_video_is_local = true
		_video_status_path = user_video_path
		_refresh_video_info_label()
		_video_player.load_clip(user_video_path, {
			"source_author": author, "source_title": title, "source_url": url,
			"loop": false, "autoplay": false,
			"caption": Loc.t("playing_local_video_fmt") % local_name
		})
		return

	_video_is_local = false
	_video_status_path = local_name if not local_name.is_empty() else "missing.mp4"
	_refresh_video_info_label()
	var missing_hint: String = (
		Loc.t("local_video_missing_hint") if not url.is_empty()
		else Loc.t("local_video_missing_no_yt_hint")
	)
	_video_player.load_clip("", {
		"source_author": author, "source_title": title, "source_url": url,
		"loop": false, "autoplay": false,
		"caption": missing_hint
	})

## Returns the raw `entries` array from `_breakdown`, initializing it if absent.
func _get_entries() -> Array:
	var entries_var: Variant = _breakdown.get("entries")
	if entries_var is Array:
		return entries_var
	var empty_arr: Array = []
	_breakdown["entries"] = empty_arr
	return empty_arr

## Extracts typed integer beat IDs from an entry dictionary.
func _extract_beat_ids(entry: Dictionary) -> Array[int]:
	var out: Array[int] = []
	var arr_var: Variant = entry.get("beat_ids")
	if arr_var is Array:
		var arr: Array = arr_var
		for item: Variant in arr:
			out.append(int(item))
	return out

## Formats seconds as `H:MM:SS` or `M:SS`.
func _format_time_str(total_sec: int) -> String:
	var clamped: int = maxi(0, total_sec)
	var hours: int = clamped / 3600
	var mins: int = (clamped % 3600) / 60
	var secs: int = clamped % 60
	if hours > 0:
		return "%d:%02d:%02d" % [hours, mins, secs]
	return "%d:%02d" % [mins, secs]

## Recomputes and caches effective total timeline duration in seconds.
func _recompute_timeline_duration() -> void:
	var dur: float = float(_breakdown.get("duration_sec", 0))
	for item_var: Variant in _get_entries():
		if item_var is Dictionary:
			var d: Dictionary = item_var
			dur = maxf(dur, float(d.get("end_sec", d.get("time_sec", 0))))
	_cached_duration_sec = maxf(dur, 60.0)

## Returns cached effective total timeline duration in seconds.
func _get_timeline_duration_sec() -> float:
	return _cached_duration_sec
## Returns the visible duration window in seconds at the current zoom level.
func _get_visible_duration_sec(total_dur: float) -> float:
	return maxf(total_dur / maxf(_zoom_level, 1.0), 10.0)

## Maps a timestamp in seconds to horizontal pixel position inside `_timeline_canvas`.
func _sec_to_canvas_x(sec: float, track_w: float, total_dur: float) -> float:
	var win_dur: float = _get_visible_duration_sec(total_dur)
	var rel: float = (sec - _view_start_sec) / win_dur
	return TRACK_PAD_X + rel * track_w

## Maps a horizontal pixel coordinate inside `_timeline_canvas` to timestamp seconds.
func _canvas_x_to_sec(pos_x: float, track_w: float, total_dur: float) -> float:
	var win_dur: float = _get_visible_duration_sec(total_dur)
	var ratio: float = clampf((pos_x - TRACK_PAD_X) / track_w, 0.0, 1.0)
	return clampf(_view_start_sec + ratio * win_dur, 0.0, total_dur)

## Synchronizes zoom label and pan scrollbar range with `_zoom_level` and `_view_start_sec`.
func _sync_zoom_controls() -> void:
	var total_dur: float = _get_timeline_duration_sec()
	var win_dur: float = _get_visible_duration_sec(total_dur)
	_view_start_sec = clampf(_view_start_sec, 0.0, maxf(total_dur - win_dur, 0.0))
	_zoom_label.text = "%s %.1fx" % [Loc.t("zoom_lbl"), _zoom_level]

	_updating_ui = true
	_pan_bar.min_value = 0.0
	_pan_bar.max_value = total_dur
	_pan_bar.page = win_dur
	_pan_bar.value = _view_start_sec
	_pan_bar.visible = (_zoom_level > 1.01)
	_updating_ui = false

## Formats a single breakdown entry row string matching `_refresh_entries_list()`.
func _format_entry_row_text(entry: Dictionary) -> String:
	var time_str: String = str(
		entry.get("time_str", _format_time_str(int(entry.get("time_sec", 0))))
	)
	var label_str: String = _get_loc_field(entry, "label")
	var tags: Array[String] = []
	for b_id: int in _extract_beat_ids(entry):
		tags.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])
	return "[%s] %s — %s" % [time_str, label_str, " + ".join(tags)]
## Rebuilds the right-hand ItemList of breakdown entries.
func _refresh_entries_list() -> void:
	_entries_list.clear()
	var entries: Array = _get_entries()
	for i: int in range(entries.size()):
		if not (entries[i] is Dictionary):
			continue
		var entry: Dictionary = entries[i]
		_entries_list.add_item(_format_entry_row_text(entry))
	if _selected_idx >= 0 and _selected_idx < _entries_list.item_count:
		_entries_list.select(_selected_idx)
		_entries_list.ensure_current_is_visible()

## Updates the Auto Pacing Analytics bar and top beat frequency histogram.
func _refresh_analytics() -> void:
	var stats: Dictionary = DataStore.Tools.compute_breakdown_stats(_breakdown)
	var total_beats: int = int(stats.get("total_beats", 0))
	var unique_count: int = int(stats.get("unique_beats_count", 0))
	var avg_sec: float = float(stats.get("avg_seconds_per_beat", 0.0))

	_total_beats_label.text = Loc.t("total_beats_fmt") % total_beats
	_unique_beats_label.text = Loc.t("unique_beats_fmt") % unique_count
	_avg_pacing_label.text = Loc.t("avg_pacing_fmt") % avg_sec

	for child: Node in _histogram_row.get_children():
		child.queue_free()

	var freq_var: Variant = stats.get("beat_frequency")
	if not (freq_var is Dictionary):
		return
	var freq_dict: Dictionary = freq_var
	var pairs: Array[Dictionary] = []
	var max_count: int = 1
	for k_var: Variant in freq_dict.keys():
		var count: int = int(freq_dict[k_var])
		max_count = maxi(max_count, count)
		pairs.append({"id": int(k_var), "count": count})
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("count", 0)) > int(b.get("count", 0))
	)

	var limit: int = mini(pairs.size(), 7)
	for i: int in range(limit):
		var item: Dictionary = pairs[i]
		var b_id: int = int(item.get("id", 0))
		var cnt: int = int(item.get("count", 0))
		var bar_box: VBoxContainer = VBoxContainer.new()
		bar_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lbl: Label = Label.new()
		lbl.text = "#%d (%d)" % [b_id, cnt]
		ThemeBuilder.set_label_tooltip(lbl, DataStore.get_beat_title(b_id))
		var bar: ProgressBar = ProgressBar.new()
		bar.custom_minimum_size = Vector2(0, 10)
		bar.max_value = float(max_count)
		bar.value = float(cnt)
		bar.show_percentage = false
		bar_box.add_child(lbl)
		bar_box.add_child(bar)
		_histogram_row.add_child(bar_box)

## Populates entry inspector controls from `_selected_idx`.
func _sync_inspector_from_selected() -> void:
	_updating_ui = true
	var entries: Array = _get_entries()
	var valid: bool = _selected_idx >= 0 and _selected_idx < entries.size()
	_start_spin.editable = valid
	_end_spin.editable = valid
	_entry_label_edit.editable = valid
	_notes_edit.editable = valid
	_delete_entry_btn.disabled = not valid
	_seek_entry_btn.disabled = not valid
	_add_tag_btn.disabled = not valid
	_clear_tags_btn.disabled = not valid

	if not valid or not (entries[_selected_idx] is Dictionary):
		_start_spin.value = 0.0
		_end_spin.value = 0.0
		_entry_label_edit.text = ""
		_notes_edit.text = ""
		_active_tags_label.text = "%s %s" % [Loc.t("assigned_lbl"), Loc.t("none_paren")]
		ThemeBuilder.configure_clipped_label(_selected_marker_label, Loc.t("timeline_hint"))
		_updating_ui = false
		return

	var entry: Dictionary = entries[_selected_idx]
	var t_sec: int = int(entry.get("time_sec", 0))
	var e_sec: int = int(entry.get("end_sec", t_sec))
	_start_spin.value = float(t_sec)
	_end_spin.value = float(e_sec)
	var sel_lbl: String = _get_loc_field(entry, "label")
	_entry_label_edit.text = sel_lbl
	_notes_edit.text = _get_loc_field(entry, "notes")

	var tags: Array[String] = []
	for b_id: int in _extract_beat_ids(entry):
		tags.append("#%d %s" % [b_id, DataStore.get_beat_title(b_id)])
	var tag_str: String = ", ".join(tags) if not tags.is_empty() else Loc.t("none_paren")
	_active_tags_label.text = "%s %s" % [Loc.t("assigned_lbl"), tag_str]
	ThemeBuilder.configure_clipped_label(
		_selected_marker_label, "[%s] %s" % [_format_time_str(t_sec), sel_lbl]
	)
	_updating_ui = false

## Updates only timestamp spinboxes and marker label during active marker drag motion.
func _sync_drag_inspector_timestamps(entry: Dictionary) -> void:
	_updating_ui = true
	var t_sec: int = int(entry.get("time_sec", 0))
	var e_sec: int = int(entry.get("end_sec", t_sec))
	_start_spin.value = float(t_sec)
	_end_spin.value = float(e_sec)
	ThemeBuilder.configure_clipped_label(
		_selected_marker_label,
		"[%s] %s" % [
			str(entry.get("time_str", _format_time_str(t_sec))),
			_get_loc_field(entry, "label")
		]
	)
	_updating_ui = false
## Sorts `_breakdown["entries"]` chronologically while keeping `_selected_idx` attached.
func _sort_entries_preserving_selection() -> void:
	var entries: Array = _get_entries()
	var selected_ref: Variant = entries[_selected_idx] if (
		_selected_idx >= 0 and _selected_idx < entries.size()
	) else null
	entries.sort_custom(func(a: Variant, b: Variant) -> bool:
		var da: Dictionary = a if a is Dictionary else {}
		var db: Dictionary = b if b is Dictionary else {}
		return int(da.get("time_sec", 0)) < int(db.get("time_sec", 0))
	)
	if selected_ref != null:
		_selected_idx = entries.find(selected_ref)

## Seeks and starts video playback at the timestamp of `entry_idx`.
func _seek_and_play_entry(entry_idx: int) -> void:
	var entries: Array = _get_entries()
	if entry_idx < 0 or entry_idx >= entries.size() or not (entries[entry_idx] is Dictionary):
		return
	var sel_entry: Dictionary = entries[entry_idx]
	var t_sec: float = float(sel_entry.get("time_sec", 0))
	_playhead_sec = t_sec
	_video_player.seek(t_sec)
	_video_player.play()
	_queue_playhead_redraw()

## Draws zoomed timeline ruler and beat markers on `_timeline_canvas`.
func _on_timeline_draw() -> void:
	var rect: Rect2 = _timeline_canvas.get_rect()
	var width: float = rect.size.x
	var height: float = rect.size.y
	var track_w: float = maxf(width - TRACK_PAD_X * 2.0, 10.0)
	var mid_y: float = height * 0.55

	var p1: Vector2 = Vector2(TRACK_PAD_X, mid_y)
	var p2: Vector2 = Vector2(width - TRACK_PAD_X, mid_y)
	_timeline_canvas.draw_line(p1, p2, ThemeBuilder.BORDER, 2.0)

	var total_dur: float = _get_timeline_duration_sec()
	var win_dur: float = _get_visible_duration_sec(total_dur)
	var view_end_sec: float = _view_start_sec + win_dur
	var entries: Array = _get_entries()
	for i: int in range(entries.size()):
		if not (entries[i] is Dictionary):
			continue
		var entry_dict: Dictionary = entries[i]
		var t_sec: float = float(entry_dict.get("time_sec", 0))
		if t_sec < _view_start_sec - 2.0 or t_sec > view_end_sec + 2.0:
			continue
		var mx: float = _sec_to_canvas_x(t_sec, track_w, total_dur)
		var is_sel: bool = (i == _selected_idx)
		var col: Color = COLOR_ACCENT if is_sel else COLOR_MARKER
		var radius: float = 7.0 if is_sel else 4.5
		var line_w: float = 2.0 if is_sel else 1.0
		_timeline_canvas.draw_line(Vector2(mx, 10.0), Vector2(mx, height - 10.0), col, line_w)
		_timeline_canvas.draw_circle(Vector2(mx, mid_y), radius, col)

## Draws only the vertical playhead cursor on `_playhead_overlay`.
func _on_playhead_draw() -> void:
	var rect: Rect2 = _playhead_overlay.get_rect()
	var track_w: float = maxf(rect.size.x - TRACK_PAD_X * 2.0, 10.0)
	var total_dur: float = _get_timeline_duration_sec()
	var view_end_sec: float = _view_start_sec + _get_visible_duration_sec(total_dur)
	if _playhead_sec >= _view_start_sec and _playhead_sec <= view_end_sec:
		var px: float = _sec_to_canvas_x(_playhead_sec, track_w, total_dur)
		_playhead_overlay.draw_line(
			Vector2(px, 4.0), Vector2(px, rect.size.y - 4.0), COLOR_PLAYHEAD, 2.0
		)
	if _timeline_canvas.has_focus():
		var focus_rect: Rect2 = Rect2(Vector2(1.0, 1.0), Vector2(rect.size.x - 2.0, rect.size.y - 2.0))
		_timeline_canvas.draw_rect(focus_rect, COLOR_ACCENT, false, 2.0)

## Resets cached playhead pixel position and queues a playhead overlay redraw.
func _queue_playhead_redraw() -> void:
	_last_playhead_px = -1
	_playhead_overlay.queue_redraw()

## Handles marker click/drag, double-click seek, wheel zoom, and middle/right-drag pan.
func _on_timeline_gui_input(event: InputEvent) -> void:
	var width: float = _timeline_canvas.size.x
	var track_w: float = maxf(width - TRACK_PAD_X * 2.0, 10.0)
	var total_dur: float = _get_timeline_duration_sec()

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.pressed:
			_timeline_canvas.grab_focus()
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_apply_zoom_at_x(_zoom_level * 1.25, mb.position.x, track_w, total_dur)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_apply_zoom_at_x(_zoom_level / 1.25, mb.position.x, track_w, total_dur)
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_panning_active = mb.pressed
			_pan_last_x = mb.position.x
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var hit_idx: int = _find_nearest_marker(mb.position.x, track_w, total_dur)
				if hit_idx >= 0:
					_selected_idx = hit_idx
					_dragging_idx = -1 if mb.double_click else hit_idx
					if _selected_idx < _entries_list.item_count:
						_entries_list.select(_selected_idx)
						_entries_list.ensure_current_is_visible()
					_sync_inspector_from_selected()
					_timeline_canvas.queue_redraw()
					if mb.double_click:
						_seek_and_play_entry(hit_idx)
			elif _dragging_idx >= 0:
				_dragging_idx = -1
				_recompute_timeline_duration()
				_sort_entries_preserving_selection()
				_refresh_entries_list()
				_refresh_analytics()
				_sync_inspector_from_selected()
				_timeline_canvas.queue_redraw()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _panning_active and _zoom_level > 1.01:
			var dx: float = mm.position.x - _pan_last_x
			_pan_last_x = mm.position.x
			var win_dur: float = _get_visible_duration_sec(total_dur)
			_view_start_sec -= (dx / track_w) * win_dur
			_sync_zoom_controls()
			_timeline_canvas.queue_redraw()
		elif _dragging_idx >= 0:
			var entries: Array = _get_entries()
			if _dragging_idx < entries.size() and entries[_dragging_idx] is Dictionary:
				var new_sec: int = int(round(_canvas_x_to_sec(mm.position.x, track_w, total_dur)))
				var entry: Dictionary = entries[_dragging_idx]
				entry["time_sec"] = new_sec
				entry["time_str"] = _format_time_str(new_sec)
				if int(entry.get("end_sec", 0)) < new_sec:
					entry["end_sec"] = new_sec + 10
				_cached_duration_sec = maxf(_cached_duration_sec, float(entry.get("end_sec", new_sec)))
				_sync_drag_inspector_timestamps(entry)
				_timeline_canvas.queue_redraw()
	elif event is InputEventKey:
		_handle_timeline_key_input(event, track_w, total_dur)


## Handles keyboard marker cycling, Enter seek, Shift+arrow nudge, Alt+arrow pan, and +/-/0 zoom.
func _handle_timeline_key_input(
	key_ev: InputEventKey,
	track_w: float,
	total_dur: float
) -> void:
	if not key_ev.pressed or not _timeline_canvas.has_focus():
		return
	if key_ev.ctrl_pressed or key_ev.meta_pressed:
		return
	var kc: Key = key_ev.keycode
	if kc == KEY_LEFT or kc == KEY_RIGHT:
		var dir: int = -1 if kc == KEY_LEFT else 1
		if key_ev.alt_pressed:
			_pan_timeline_by_dir(dir, total_dur)
		elif key_ev.shift_pressed:
			_nudge_selected_marker(dir, total_dur)
		else:
			_cycle_selected_marker(dir, total_dur)
		_timeline_canvas.accept_event()
		return
	match kc:
		KEY_ENTER, KEY_KP_ENTER:
			if _selected_idx >= 0:
				_seek_and_play_entry(_selected_idx)
			_timeline_canvas.accept_event()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			_zoom_timeline_keyboard(1.25, track_w, total_dur)
			_timeline_canvas.accept_event()
		KEY_MINUS, KEY_KP_SUBTRACT:
			_zoom_timeline_keyboard(1.0 / 1.25, track_w, total_dur)
			_timeline_canvas.accept_event()
		KEY_0, KEY_KP_0:
			_on_reset_zoom_pressed()
			_timeline_canvas.accept_event()
		KEY_DELETE, KEY_BACKSPACE:
			if not key_ev.echo and not key_ev.alt_pressed and not key_ev.shift_pressed:
				var entries: Array = _get_entries()
				if _selected_idx >= 0 and _selected_idx < entries.size():
					_on_delete_entry_pressed()
					_timeline_canvas.accept_event()


## Steps `_selected_idx` forward or backward across timeline markers.
func _cycle_selected_marker(dir: int, total_dur: float) -> void:
	var entries: Array = _get_entries()
	if entries.is_empty():
		return
	if _selected_idx < 0:
		_selected_idx = 0
	else:
		_selected_idx = clampi(_selected_idx + dir, 0, entries.size() - 1)
	_refresh_entries_list()
	_sync_inspector_from_selected()
	_ensure_selected_marker_visible(total_dur)
	_timeline_canvas.queue_redraw()


## Nudges the selected marker's timestamp by `delta_sec` seconds and re-sorts entries.
func _nudge_selected_marker(delta_sec: int, total_dur: float) -> void:
	var entries: Array = _get_entries()
	if _selected_idx < 0 or _selected_idx >= entries.size():
		return
	if not (entries[_selected_idx] is Dictionary):
		return
	var entry: Dictionary = entries[_selected_idx]
	var cur_sec: int = int(entry.get("time_sec", 0))
	var new_sec: int = clampi(cur_sec + delta_sec, 0, int(round(total_dur)))
	entry["time_sec"] = new_sec
	entry["time_str"] = _format_time_str(new_sec)
	if int(entry.get("end_sec", 0)) < new_sec:
		entry["end_sec"] = new_sec + 10
	_sort_entries_preserving_selection()
	_refresh_entries_list()
	_refresh_analytics()
	_sync_inspector_from_selected()
	_ensure_selected_marker_visible(total_dur)
	_timeline_canvas.queue_redraw()


## Pans the zoomed timeline window left (`-1`) or right (`+1`).
func _pan_timeline_by_dir(dir: int, total_dur: float) -> void:
	if _zoom_level <= 1.01:
		return
	var win_dur: float = _get_visible_duration_sec(total_dur)
	_view_start_sec += float(dir) * win_dur * 0.15
	_sync_zoom_controls()
	_timeline_canvas.queue_redraw()


## Zooms the timeline anchored on the selected marker (or canvas center if none).
func _zoom_timeline_keyboard(factor: float, track_w: float, total_dur: float) -> void:
	var anchor_x: float = _timeline_canvas.size.x * 0.5
	var entries: Array = _get_entries()
	if _selected_idx >= 0 and _selected_idx < entries.size() and entries[_selected_idx] is Dictionary:
		var sel_d: Dictionary = entries[_selected_idx]
		var mx: float = _sec_to_canvas_x(float(sel_d.get("time_sec", 0)), track_w, total_dur)
		if mx >= TRACK_PAD_X and mx <= _timeline_canvas.size.x - TRACK_PAD_X:
			anchor_x = mx
	_apply_zoom_at_x(_zoom_level * factor, anchor_x, track_w, total_dur)


## Adjusts `_view_start_sec` when zoomed in so the selected marker stays visible.
func _ensure_selected_marker_visible(total_dur: float) -> void:
	if _zoom_level <= 1.01:
		return
	var entries: Array = _get_entries()
	if _selected_idx < 0 or _selected_idx >= entries.size():
		return
	if not (entries[_selected_idx] is Dictionary):
		return
	var sel_d: Dictionary = entries[_selected_idx]
	var t_sec: float = float(sel_d.get("time_sec", 0))
	var win_dur: float = _get_visible_duration_sec(total_dur)
	if t_sec < _view_start_sec or t_sec > _view_start_sec + win_dur:
		_view_start_sec = t_sec - win_dur * 0.5
		_sync_zoom_controls()

## Applies zoom factor centered around the timestamp under `mouse_x`.
func _apply_zoom_at_x(
	target_zoom: float,
	mouse_x: float,
	track_w: float,
	total_dur: float
) -> void:
	var anchor_sec: float = _canvas_x_to_sec(mouse_x, track_w, total_dur)
	_zoom_level = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM)
	var new_win_dur: float = _get_visible_duration_sec(total_dur)
	var ratio: float = clampf((mouse_x - TRACK_PAD_X) / track_w, 0.0, 1.0)
	_view_start_sec = anchor_sec - ratio * new_win_dur
	_sync_zoom_controls()
	_timeline_canvas.queue_redraw()

## Finds the closest visible marker index within 14px horizontally, or `-1` if none.
func _find_nearest_marker(mouse_x: float, track_w: float, total_dur: float) -> int:
	var entries: Array = _get_entries()
	var best_idx: int = -1
	var best_dist: float = 14.0
	for i: int in range(entries.size()):
		if not (entries[i] is Dictionary):
			continue
		var entry_dict: Dictionary = entries[i]
		var mx: float = _sec_to_canvas_x(float(entry_dict.get("time_sec", 0)), track_w, total_dur)
		var dist: float = absf(mouse_x - mx)
		if dist < best_dist:
			best_dist = dist
			best_idx = i
	return best_idx

## Selects a different breakdown from the top dropdown.
func _on_breakdown_selected(index: int) -> void:
	var vid_id: String = str(_breakdown_option.get_item_metadata(index))
	if not vid_id.is_empty():
		_load_breakdown_by_id(vid_id)

## Opens the New Video Breakdown dialog.
func _on_new_breakdown_pressed() -> void:
	_dlg_id_edit.text = ""
	_dlg_title_edit.text = ""
	_dlg_author_edit.text = ""
	_dlg_url_edit.text = ""
	_dlg_local_edit.text = ""
	FocusLifecycleCls.open_modal(_new_dialog, _dlg_id_edit, _new_btn)


## Creates and saves a new custom video breakdown from dialog inputs.
func _on_new_dialog_confirmed() -> void:
	var vid_id: String = _dlg_id_edit.text.strip_edges().to_lower().replace(" ", "_")
	if vid_id.is_empty():
		vid_id = "custom_%d" % int(Time.get_unix_time_from_system())
	var safe_local: String = DataStore.sanitize_video_filename(_dlg_local_edit.text)
	var new_bd: Dictionary = {
		"video_id": vid_id,
		"title": _dlg_title_edit.text.strip_edges() if not _dlg_title_edit.text.is_empty() else vid_id,
		"author": _dlg_author_edit.text.strip_edges(),
		"url": _dlg_url_edit.text.strip_edges(),
		"local_filename": safe_local,
		"duration_sec": int(_dlg_duration_spin.value),
		"entries": []
	}
	DataStore.save_breakdown(vid_id, new_bd)
	refresh_breakdowns_list(vid_id)
	_has_custom_status = true
	ThemeBuilder.configure_clipped_label(_status_label, Loc.t("created_breakdown_fmt") % vid_id)

## Saves active breakdown edits to `user://breakdowns/`.
func _on_save_pressed() -> void:
	if _current_video_id.is_empty():
		return
	var saved_path: String = DataStore.save_breakdown(_current_video_id, _breakdown)
	_refresh_breakdown_option_titles()
	_has_custom_status = true
	ThemeBuilder.configure_clipped_label(_status_label, Loc.t("saved_breakdown_fmt") % saved_path)
	UIFeedbackCls.flash_saved_button(_save_btn, self, "save_btn")

## Resets active breakdown to built-in default if available.
func _on_reset_pressed() -> void:
	if _current_video_id.is_empty():
		return
	_breakdown = DataStore.reset_breakdown(_current_video_id)
	_refresh_breakdown_option_titles()
	_recompute_timeline_duration()
	_selected_idx = 0 if not _get_entries().is_empty() else -1
	_load_video_for_breakdown()
	_refresh_entries_list()
	_refresh_analytics()
	_sync_zoom_controls()
	_sync_inspector_from_selected()
	_timeline_canvas.queue_redraw()
	_has_custom_status = true
	ThemeBuilder.configure_clipped_label(
		_status_label, Loc.t("reset_breakdown_fmt") % _current_video_id
	)

## Exports current breakdown as formatted Markdown into `DataStore.md_export_dir`.
func _on_export_md_pressed() -> void:
	if _breakdown.is_empty():
		return
	var md_text: String = DataStore.Tools.format_breakdown_markdown(_breakdown)
	var out_path: String = DataStore.export_markdown(_current_video_id + "_breakdown", md_text)
	_has_custom_status = true
	ThemeBuilder.configure_clipped_label(_status_label, Loc.t("exported_md_fmt") % out_path)

## Exports all breakdowns to a JSONL training dataset in `user://datasets/`.
func _on_export_jsonl_pressed() -> void:
	var result: Dictionary = DataStore.export_breakdowns_jsonl("kgb_breakdowns.jsonl")
	var err_msg: String = str(result.get("error", ""))
	_has_custom_status = true
	if not err_msg.is_empty():
		ThemeBuilder.configure_clipped_label(_status_label, Loc.t("jsonl_error_fmt") % err_msg)
		return
	ThemeBuilder.configure_clipped_label(
		_status_label,
		Loc.t("jsonl_exported_fmt") % [
			int(result.get("record_count", 0)),
			str(result.get("global_path", ""))
		]
	)

## Opens the active video's YouTube URL at the selected entry's timestamp.
func _on_youtube_pressed() -> void:
	var base_url: String = str(_breakdown.get("url", "")).strip_edges()
	if base_url.is_empty():
		_has_custom_status = true
		ThemeBuilder.configure_clipped_label(_status_label, Loc.t("no_yt_url"))
		return
	var entries: Array = _get_entries()
	var t_sec: int = 0
	if _selected_idx >= 0 and _selected_idx < entries.size() and entries[_selected_idx] is Dictionary:
		var sel_entry: Dictionary = entries[_selected_idx]
		t_sec = int(sel_entry.get("time_sec", 0))
	var sep: String = "&" if base_url.contains("?") else "?"
	var target_url: String = "%s%st=%ds" % [base_url, sep, t_sec]
	_has_custom_status = true
	if SafeLauncherCls.open_web_url(target_url):
		ThemeBuilder.configure_clipped_label(
			_status_label, Loc.t("opened_yt_fmt") % _format_time_str(t_sec)
		)
	else:
		ThemeBuilder.configure_clipped_label(_status_label, Loc.t("invalid_url_blocked"))

## Opens the file picker to link a local walkthrough video to the active breakdown.
func _on_link_video_pressed() -> void:
	if _current_video_id.is_empty() or _is_linking_video:
		return
	_link_video_dialog.popup_centered_ratio(0.65)

## Copies or links the chosen local video into `user://videos/`, saves, and reloads player.
func _on_link_video_selected(file_path: String) -> void:
	if _current_video_id.is_empty() or _is_linking_video:
		return
	var target_video_id: String = _current_video_id
	var plan: Dictionary = DataStore.prepare_breakdown_video_copy(file_path, target_video_id)
	_has_custom_status = true
	if plan.is_empty():
		ThemeBuilder.configure_clipped_label(_status_label, Loc.t("link_video_failed"))
		return
	var target_name: String = str(plan.get("target_name", ""))
	if not bool(plan.get("needs_copy", true)):
		_finalize_linked_video(target_video_id, target_name)
		return
	if _video_is_local and _video_status_path == "user://videos/" + target_name:
		_video_player.release_stream()
	_is_linking_video = true
	_link_video_btn.disabled = true
	ThemeBuilder.configure_clipped_label(_status_label, Loc.t("linking_video_copying"))
	var src_abs: String = str(plan.get("src_abs", ""))
	var dest_abs: String = str(plan.get("dest_abs", ""))
	_link_video_task_id = WorkerThreadPool.add_task(
		_worker_link_breakdown_video.bind(src_abs, dest_abs, target_video_id, target_name),
		false,
		"BreakdownVideoCopy"
	)

## Worker routine copying a breakdown video off the main thread.
func _worker_link_breakdown_video(
	src_abs: String,
	dest_abs: String,
	target_video_id: String,
	target_name: String
) -> void:
	var copy_err: Error = MediaStoreHelper.copy_file_atomic(src_abs, dest_abs)
	call_deferred(&"_on_link_video_copy_finished", target_video_id, target_name, copy_err == OK)

## Finalizes an async breakdown video copy on the main thread after reaping the worker task.
func _on_link_video_copy_finished(
	target_video_id: String,
	target_name: String,
	success: bool
) -> void:
	if _link_video_task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_link_video_task_id)
		_link_video_task_id = -1
	_is_linking_video = false
	if not is_inside_tree():
		return
	_link_video_btn.disabled = false
	_has_custom_status = true
	if not success:
		ThemeBuilder.configure_clipped_label(_status_label, Loc.t("link_video_failed"))
		return
	_finalize_linked_video(target_video_id, target_name)

## Persists `local_filename` on `target_video_id` and reloads player only if still active.
func _finalize_linked_video(target_video_id: String, target_name: String) -> void:
	if target_video_id == _current_video_id:
		_breakdown["local_filename"] = target_name
		DataStore.save_breakdown(target_video_id, _breakdown)
		_load_video_for_breakdown()
	else:
		var target_bd: Dictionary = DataStore.load_breakdown(target_video_id)
		if not target_bd.is_empty():
			target_bd["local_filename"] = target_name
			DataStore.save_breakdown(target_video_id, target_bd)
	ThemeBuilder.configure_clipped_label(_status_label, Loc.t("linked_video_fmt") % target_name)

## Inserts a new beat entry at the current video playhead position.
func _on_add_at_playhead_pressed() -> void:
	var pos_sec: int = int(round(_video_player.get_playback_position()))
	if pos_sec <= 0 and _playhead_sec > 0.0:
		pos_sec = int(round(_playhead_sec))
	var entries: Array = _get_entries()
	var new_entry: Dictionary = {
		"id": "%s_%d" % [_current_video_id, entries.size() + 1],
		"time_sec": pos_sec,
		"time_str": _format_time_str(pos_sec),
		"end_sec": pos_sec + 15,
		"beat_ids": [1],
		"label": Loc.t("new_beat_default", "en"),
		"label_ru": Loc.t("new_beat_default", "ru"),
		"notes": "",
		"notes_ru": ""
	}
	entries.append(new_entry)
	_recompute_timeline_duration()
	_selected_idx = entries.size() - 1
	_sort_entries_preserving_selection()
	_refresh_entries_list()
	_refresh_analytics()
	_sync_inspector_from_selected()
	_timeline_canvas.queue_redraw()

## Resets timeline zoom back to `1.0x` full view.
func _on_reset_zoom_pressed() -> void:
	_zoom_level = 1.0
	_view_start_sec = 0.0
	_sync_zoom_controls()
	_timeline_canvas.queue_redraw()

## Updates `_view_start_sec` when the horizontal pan scrollbar moves.
func _on_pan_bar_changed(val: float) -> void:
	if _updating_ui:
		return
	_view_start_sec = val
	_timeline_canvas.queue_redraw()

## Selects entry index from ItemList and updates inspector/playhead cursor.
func _on_entry_selected(index: int) -> void:
	_selected_idx = index
	_sync_inspector_from_selected()
	var entries: Array = _get_entries()
	if index >= 0 and index < entries.size() and entries[index] is Dictionary:
		var sel_entry: Dictionary = entries[index]
		var t_sec: float = float(sel_entry.get("time_sec", 0))
		_playhead_sec = t_sec
		if _video_player.get_stream_length() > 30.0:
			_video_player.seek(t_sec)
	_timeline_canvas.queue_redraw()

## Double-clicking an entry in ItemList seeks and immediately plays video at that timestamp.
func _on_entry_activated(index: int) -> void:
	_selected_idx = index
	_sync_inspector_from_selected()
	_seek_and_play_entry(index)

## Updates selected entry start timestamp.
func _on_start_sec_changed(val: float) -> void:
	if _updating_ui:
		return
	var entries: Array = _get_entries()
	if _selected_idx >= 0 and _selected_idx < entries.size() and entries[_selected_idx] is Dictionary:
		var sec_int: int = int(val)
		entries[_selected_idx]["time_sec"] = sec_int
		entries[_selected_idx]["time_str"] = _format_time_str(sec_int)
		_recompute_timeline_duration()
		_sort_entries_preserving_selection()
		_refresh_entries_list()
		_refresh_analytics()
		_timeline_canvas.queue_redraw()

## Updates selected entry end timestamp.
func _on_end_sec_changed(val: float) -> void:
	if _updating_ui:
		return
	var entries: Array = _get_entries()
	if _selected_idx >= 0 and _selected_idx < entries.size() and entries[_selected_idx] is Dictionary:
		entries[_selected_idx]["end_sec"] = int(val)
		_recompute_timeline_duration()
		_refresh_analytics()

## Seeks and plays video playhead at selected entry start timestamp.
func _on_seek_entry_pressed() -> void:
	_seek_and_play_entry(_selected_idx)

## Deletes the currently selected timeline entry.
func _on_delete_entry_pressed() -> void:
	var entries: Array = _get_entries()
	if _selected_idx < 0 or _selected_idx >= entries.size():
		return
	entries.remove_at(_selected_idx)
	_recompute_timeline_duration()
	if entries.is_empty():
		_selected_idx = -1
	else:
		_selected_idx = clampi(_selected_idx, 0, entries.size() - 1)
	_refresh_entries_list()
	_refresh_analytics()
	_sync_inspector_from_selected()
	_timeline_canvas.queue_redraw()

## Updates selected entry label text incrementally without rebuilding all rows.
func _on_entry_label_changed(new_text: String) -> void:
	if _updating_ui:
		return
	var entries: Array = _get_entries()
	if _selected_idx >= 0 and _selected_idx < entries.size() and entries[_selected_idx] is Dictionary:
		var entry: Dictionary = entries[_selected_idx]
		_set_loc_field(entry, "label", new_text)
		if _selected_idx < _entries_list.item_count:
			_entries_list.set_item_text(_selected_idx, _format_entry_row_text(entry))
		var t_sec: int = int(entry.get("time_sec", 0))
		ThemeBuilder.configure_clipped_label(
			_selected_marker_label, "[%s] %s" % [_format_time_str(t_sec), new_text]
		)

## Appends selected beat ID to the current entry's multi-beat combo array.
func _on_add_tag_pressed() -> void:
	var entries: Array = _get_entries()
	if _selected_idx < 0 or _selected_idx >= entries.size():
		return
	if not (entries[_selected_idx] is Dictionary):
		return
	var sel: int = _beat_picker_option.selected
	if sel < 0:
		return
	var beat_id: int = _beat_picker_option.get_item_id(sel)
	var ids: Array[int] = _extract_beat_ids(entries[_selected_idx])
	if not ids.has(beat_id):
		ids.append(beat_id)
	entries[_selected_idx]["beat_ids"] = ids
	_refresh_entries_list()
	_refresh_analytics()
	_sync_inspector_from_selected()

## Clears all beat tags from the selected entry.
func _on_clear_tags_pressed() -> void:
	var entries: Array = _get_entries()
	if _selected_idx >= 0 and _selected_idx < entries.size() and entries[_selected_idx] is Dictionary:
		var empty_ids: Array[int] = []
		entries[_selected_idx]["beat_ids"] = empty_ids
		_refresh_entries_list()
		_refresh_analytics()
		_sync_inspector_from_selected()

## Updates selected entry detailed notes.
func _on_notes_changed() -> void:
	if _updating_ui:
		return
	var entries: Array = _get_entries()
	if _selected_idx >= 0 and _selected_idx < entries.size() and entries[_selected_idx] is Dictionary:
		_set_loc_field(entries[_selected_idx], "notes", _notes_edit.text)

## Updates playhead overlay when visible and rounded pixel X changes by at least 1 pixel.
func _on_video_position_changed(position_sec: float) -> void:
	_playhead_sec = position_sec
	if not _playhead_overlay.is_visible_in_tree():
		return
	var track_w: float = maxf(_playhead_overlay.size.x - TRACK_PAD_X * 2.0, 10.0)
	var total_dur: float = _get_timeline_duration_sec()
	var view_end_sec: float = _view_start_sec + _get_visible_duration_sec(total_dur)
	var next_px: int = -1
	if _playhead_sec >= _view_start_sec and _playhead_sec <= view_end_sec:
		next_px = int(round(_sec_to_canvas_x(_playhead_sec, track_w, total_dur)))
	if next_px == _last_playhead_px:
		return
	_last_playhead_px = next_px
	_playhead_overlay.queue_redraw()

## Refreshes localized UI chrome and beat titles on global language toggle (deferred while hidden).
func _on_language_changed(_lang_code: String) -> void:
	if not is_visible_in_tree():
		_localization_dirty = true
		return
	_flush_localization()

## Flushes deferred localization once when the timeline editor becomes visible.
func _on_visibility_changed() -> void:
	if not is_visible_in_tree() or not _localization_dirty:
		return
	_flush_localization()

## Applies localized chrome and, if initialized, refreshes dropdown titles, entries, and inspector.
func _flush_localization() -> void:
	_localization_dirty = false
	_localization_flush_count += 1
	_apply_localization()
	if not _data_initialized:
		return
	_refresh_breakdown_option_titles()
	_populate_beat_picker()
	_refresh_entries_list()
	_refresh_analytics()
	_sync_inspector_from_selected()


## Handles centralized desktop shortcuts dispatched from BeatsLibraryTab.
func handle_shortcut_action(action_name: StringName) -> bool:
	var handled: bool = true
	var track_w: float = maxf(_timeline_canvas.size.x - TRACK_PAD_X * 2.0, 10.0)
	var mid_x: float = _timeline_canvas.size.x * 0.5
	if action_name == &"save":
		_on_save_pressed()
	elif action_name == &"new_item":
		_on_add_at_playhead_pressed()
	elif action_name == &"export":
		_on_export_md_pressed()
	elif action_name == &"zoom_in":
		_apply_zoom_at_x(_zoom_level * 1.25, mid_x, track_w, _get_timeline_duration_sec())
	elif action_name == &"zoom_out":
		_apply_zoom_at_x(_zoom_level / 1.25, mid_x, track_w, _get_timeline_duration_sec())
	elif action_name == &"zoom_reset":
		_on_reset_zoom_pressed()
	elif action_name == &"delete_item":
		var entries: Array = _get_entries()
		if _selected_idx >= 0 and _selected_idx < entries.size():
			_on_delete_entry_pressed()
		else:
			handled = false
	else:
		handled = false
	return handled
