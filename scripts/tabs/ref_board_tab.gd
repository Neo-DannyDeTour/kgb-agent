# gdlint: ignore = max-public-methods
## Reference board tab with PureRef-style image canvas and external video/audio sidebar.
class_name RefBoardTab
extends MarginContainer

## Context menu command identifiers for right-click canvas actions.
enum ContextCmd {
	ADD_IMAGES,
	PASTE_CLIPBOARD,
	GROUP_SELECTED,
	DUPLICATE_SELECTED,
	DELETE_SELECTED,
	FIT_ALL,
	ALIGN_ROW,
	TIDY_GRID
}

## Preloaded schema, theme, image card, note card, and canvas helpers.
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const ThemeBuilderCls = preload("res://scripts/ui/theme_builder.gd")
const RefImageCardCls = preload("res://scripts/ui/ref_image_card.gd")
const RefNoteCardCls = preload("res://scripts/ui/ref_note_card.gd")
const RefGroupBoxCls = preload("res://scripts/ui/ref_group_box.gd")
const RefCanvasCls = preload("res://scripts/ui/ref_canvas.gd")

## Centralized URL and local media launcher preload.
const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")

## Preloaded [UIFeedback] helper for viewport-clamped popup dialogs.
const UIFeedbackCls = preload("res://scripts/ui/ui_feedback.gd")

## Shared WorkerThreadPool loader for async image decode and background file copies.
const RefMediaLoaderCls = preload("res://scripts/ui/ref_media_loader.gd")

const FocusLifecycleCls = preload("res://scripts/ui/focus_lifecycle.gd")

## Horizontal stride between chapter frames in All-Chapters Mega-Board mode.
const MEGA_FRAME_STRIDE: float = 1400.0
const MEGA_FRAME_WIDTH: float = 1300.0
const MEGA_FRAME_MIN_HEIGHT: float = 900.0
const MEGA_HEADER_H: float = 40.0
const MEGA_PAD: float = 24.0

## Supported media extensions and sidebar badge colors.
const IMAGE_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp", "svg"]
const VIDEO_EXTS: Array[String] = ["mp4", "mkv", "webm", "mov", "avi"]
const AUDIO_EXTS: Array[String] = ["wav", "mp3", "ogg", "flac", "m4a"]
const BADGE_VID_BG: Color = Color(0.145098, 0.388235, 0.921569, 1.0)
const BADGE_AUD_BG: Color = Color(0.486275, 0.227451, 0.929412, 1.0)
const BADGE_SHEETS_BG: Color = Color(0.086275, 0.639216, 0.290196, 1.0)
const BADGE_DOCS_BG: Color = Color(0.145098, 0.388235, 0.921569, 1.0)
const BADGE_YT_BG: Color = Color(0.862745, 0.149020, 0.149020, 1.0)
const BADGE_GH_BG: Color = Color(0.278431, 0.333333, 0.411765, 1.0)
const BADGE_MIRO_BG: Color = Color(0.850980, 0.466667, 0.023529, 1.0)
const BADGE_WEB_BG: Color = Color(0.054902, 0.647059, 0.913725, 1.0)

## Uniform spacing in world pixels used by Align Row and Tidy Grid commands.
const ARRANGE_SPACING: float = 16.0

## Debounce interval in seconds for coalescing pan/zoom view persistence.
const VIEW_SAVE_DEBOUNCE_SEC: float = 0.4

## Debounce interval in seconds for coalescing arrow-key card nudge/resize persistence.
const CARD_SAVE_DEBOUNCE_SEC: float = 0.35

## Padding added around selected cards when wrapping them in a new [RefGroupBox].
const GROUP_PAD_SIDE: float = 20.0
const GROUP_PAD_TOP: float = 48.0
const GROUP_PAD_BOTTOM: float = 20.0

## World-space offset applied to duplicated cards.
const DUPLICATE_OFFSET: Vector2 = Vector2(28.0, 28.0)

## Currently loaded normalized V2 game project dictionary.
var _project: Dictionary = {}
var _all_chapters_mode: bool = false
var _media_filter: String = "all"
var _uid_counter: int = 0
var _suppress_ui_events: bool = false
var _mega_offsets: Dictionary = {}
var _focused_card_ch_id: String = ""
var _focused_card_id: String = ""
var _focused_group_ch_id: String = ""
var _focused_group_id: String = ""

## Cached chapter ID -> frame PanelContainer mapping in Mega-Board mode.
var _mega_frames: Dictionary = {}

## Live card lookup keyed by `chapter_id::card_id`.
var _cards_by_key: Dictionary = {}

## Live group box lookup keyed by `chapter_id::group_id`.
var _groups_by_key: Dictionary = {}

## Live sticky note lookup keyed by `chapter_id::note_id`.
var _notes_by_key: Dictionary = {}

## Currently selected card keys (`chapter_id::card_id` -> `{ch_id, card_id}`).
var _selected_cards: Dictionary = {}

## Currently selected note keys (`chapter_id::note_id` -> `{ch_id, note_id}`).
var _selected_notes: Dictionary = {}

## Currently selected group keys (`chapter_id::group_id` -> `{ch_id, group_id}`).
var _selected_groups: Dictionary = {}

## Compact floating status toast label over the canvas.
var _status_toast: Label = null

## Timer hiding `_status_toast` automatically.
var _toast_timer: Timer = null

## Compact AcceptDialog for adding web link references.
var _link_dialog: AcceptDialog = null
var _link_title_edit: LineEdit = null
var _link_url_edit: LineEdit = null
var _link_notes_edit: LineEdit = null
var _link_err_lbl: Label = null

## Pending scan state captured before opening the missing-files folder picker.
var _pending_rescan_copied: int = 0
var _pending_rescan_missing: Array[Dictionary] = []

## Active group drag key and snapshotted moving card keys so bystanders are never scooped up.
var _active_drag_group_key: String = ""
var _active_drag_group_card_keys: Array[String] = []

## Target world position captured from double-click or context menu before opening file dialog.
var _pending_add_world_pos: Vector2 = Vector2.ZERO
var _has_pending_add_pos: bool = false

## Right-click context menu world position used by `Add Image(s)...` and `Paste`.
var _context_world_pos: Vector2 = Vector2.ZERO

## Right-click popup menu attached to this tab.
var _context_menu: PopupMenu = null

## Shared async image decode and file-copy coordinator.
var _media_loader: RefMediaLoaderCls = RefMediaLoaderCls.new()

## Monotonic generation counter discarding stale worker results across rebuilds.
var _canvas_generation: int = 0

## One-shot timer debouncing project writes during rapid pan/zoom events.
var _view_save_timer: Timer = null

## True when pan/zoom view state has pending unsaved changes.
var _pending_view_save: bool = false

## Project ID associated with pending debounced view changes.
var _pending_view_project_id: String = ""

## One-shot timer debouncing project writes during rapid arrow-key card nudges/resizes.
var _card_save_timer: Timer = null

## True when keyboard card nudges/resizes have pending unsaved changes.
var _pending_card_save: bool = false

## Project ID associated with pending debounced card changes.
var _pending_card_project_id: String = ""

## History label used when flushing pending debounced card or group nudges.
var _pending_nudge_history_label: String = "Ref Board: Move Card"

## True when structural changes occurred while this tab was hidden.
var _structure_dirty: bool = false

## Deferred dirty flags when global project, chapter, or language signals fire while hidden.
var _project_dirty: bool = false
var _chapter_dirty: bool = false
var _pending_chapter_id: String = ""
var _locale_dirty: bool = false

## Lightweight rebuild telemetry counters for headless benchmarks and regression tests.
var _refresh_count: int = 0
var _locale_refresh_count: int = 0

## Chapter selection dropdown in the top toolbar.
@onready var _chapter_opt: OptionButton = $RootVBox/Toolbar/Margin/HBox/ChapterOpt

## Toggle button switching between single-chapter and All-Chapters Mega-Board mode.
@onready var _all_chapters_btn: Button = $RootVBox/Toolbar/Margin/HBox/AllChaptersBtn

## Button opening the multi-image file picker dialog.
@onready var _add_images_btn: Button = $RootVBox/Toolbar/Margin/HBox/AddImagesBtn

## Button spawning a new sticky note card on the canvas.
@onready var _add_note_btn: Button = $RootVBox/Toolbar/Margin/HBox/AddNoteBtn

## Button grouping selected cards/notes into a comment box.
@onready var _group_selected_btn: Button = $RootVBox/Toolbar/Margin/HBox/GroupSelectedBtn

## Button scanning chapters for missing/external media and copying into project folder.
@onready var _rescan_copy_btn: Button = $RootVBox/Toolbar/Margin/HBox/RescanCopyBtn

## Button fitting all visible reference items into the canvas viewport.
@onready var _fit_btn: Button = $RootVBox/Toolbar/Margin/HBox/FitBtn

## Button resetting canvas zoom back to 100%.
@onready var _reset_zoom_btn: Button = $RootVBox/Toolbar/Margin/HBox/ResetZoomBtn

## Live zoom percentage readout label.
@onready var _zoom_lbl: Label = $RootVBox/Toolbar/Margin/HBox/ZoomLbl

## Checkbox controlling whether dropped/added files copy into `user://projects_media/`.
@onready var _copy_local_chk: CheckBox = $RootVBox/Toolbar/Margin/HBox/CopyLocalChk

## Left sidebar header label for video and audio references.
@onready var _media_hdr: Label = $RootVBox/MainSplit/MediaSidebar/SidebarVBox/MediaHdr

## Filter toggle button showing all media references.
@onready var _filter_all_btn: Button = $RootVBox/MainSplit/MediaSidebar/SidebarVBox/FilterRow/AllBtn

## Filter toggle button showing only video references.
@onready var _filter_video_btn: Button = (
	$RootVBox/MainSplit/MediaSidebar/SidebarVBox/FilterRow/VideoBtn
)

## Filter toggle button showing only audio references.
@onready var _filter_audio_btn: Button = (
	$RootVBox/MainSplit/MediaSidebar/SidebarVBox/FilterRow/AudioBtn
)

## Filter toggle button showing only web link references.
@onready var _filter_links_btn: Button = (
	$RootVBox/MainSplit/MediaSidebar/SidebarVBox/FilterRow/LinksBtn
)

## Button opening the video/audio file picker dialog.
@onready var _add_media_btn: Button = (
	$RootVBox/MainSplit/MediaSidebar/SidebarVBox/AddRow/AddMediaBtn
)

## Button opening the Add Link dialog.
@onready var _add_link_btn: Button = (
	$RootVBox/MainSplit/MediaSidebar/SidebarVBox/AddRow/AddLinkBtn
)

## Scrollable container holding media reference rows.
@onready var _media_list: VBoxContainer = (
	$RootVBox/MainSplit/MediaSidebar/SidebarVBox/MediaScroll/MediaList
)

## PureRef-style pan/zoom canvas node.
@onready var _canvas: RefCanvasCls = $RootVBox/MainSplit/CanvasWrap/RefCanvas

## Subtle centered empty-state hint over the canvas.
@onready var _empty_hint: Label = $RootVBox/MainSplit/CanvasWrap/EmptyHint

## Multi-file dialog for importing reference images.
@onready var _image_dialog: FileDialog = $ImageFileDialog

## Multi-file dialog for importing external video/audio references.
@onready var _media_dialog: FileDialog = $MediaFileDialog

## Directory picker dialog for re-linking missing media files.
@onready var _rescan_dir_dialog: FileDialog = $RescanDirDialog


## Initializes signals, dialogs, localization, and loads the active project.
func _ready() -> void:
	set_process(false)
	set_physics_process(false)
	_verify_invariants()
	_configure_dialogs()
	_build_context_menu()
	_build_link_dialog()
	_build_status_toast()
	_view_save_timer = Timer.new()
	_view_save_timer.wait_time = VIEW_SAVE_DEBOUNCE_SEC
	_view_save_timer.one_shot = true
	_view_save_timer.timeout.connect(_flush_pending_view_save)
	add_child(_view_save_timer)
	_card_save_timer = Timer.new()
	_card_save_timer.wait_time = CARD_SAVE_DEBOUNCE_SEC
	_card_save_timer.one_shot = true
	_card_save_timer.timeout.connect(_flush_pending_card_save)
	add_child(_card_save_timer)
	_connect_signals()
	_apply_locale()
	_load_active_project()


## Drains bounded async texture uploads and background file copies, pausing when idle.
func _process(_delta: float) -> void:
	_drain_copy_results()
	_media_loader.drain_image_uploads(
		_canvas_generation, Callable(self, &"_on_card_texture_loaded")
	)
	_media_loader.reap_completed_tasks()
	if not _media_loader.has_pending_work():
		set_process(false)


## Flushes pending view/card changes on hide/close and reloads deferred structural edits on show.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_flush_pending_card_save()
		_flush_pending_view_save()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree():
			_flush_pending_card_save()
			_flush_pending_view_save()
		else:
			_flush_deferred_state()


## Flushes pending saves, stops worker tasks, and disconnects all global signals on exit tree.
func _exit_tree() -> void:
	set_process(false)
	_media_loader.shutdown()
	_flush_pending_card_save()
	_flush_pending_view_save()
	if Events.project_opened.is_connected(_on_project_opened):
		Events.project_opened.disconnect(_on_project_opened)
	if Events.project_structure_changed.is_connected(_on_project_structure_changed):
		Events.project_structure_changed.disconnect(_on_project_structure_changed)
	if Events.active_chapter_changed.is_connected(_on_active_chapter_changed):
		Events.active_chapter_changed.disconnect(_on_active_chapter_changed)
	if Events.flush_pending_edits_requested.is_connected(_on_flush_pending_edits_requested):
		Events.flush_pending_edits_requested.disconnect(_on_flush_pending_edits_requested)
	if Events.language_changed.is_connected(_on_language_changed):
		Events.language_changed.disconnect(_on_language_changed)
	var win: Window = get_window()
	if win != null and win.files_dropped.is_connected(_on_files_dropped):
		win.files_dropped.disconnect(_on_files_dropped)


## Handles Ref Board shortcuts (`C`, `Ctrl+V`, `Ctrl+D`, `Delete`/`Backspace`) when tab is visible.
func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _project.is_empty():
		return
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event
	if not key_ev.pressed or key_ev.echo:
		return
	var vp: Viewport = get_viewport()
	var focus_owner: Control = vp.gui_get_focus_owner() if vp != null else null
	if focus_owner is LineEdit or focus_owner is TextEdit or focus_owner is CodeEdit:
		return
	var cmd_held: bool = key_ev.ctrl_pressed or key_ev.meta_pressed
	var handled: bool = false
	if key_ev.keycode == KEY_C and not cmd_held and not key_ev.alt_pressed:
		handled = _group_selected_cards()
	elif key_ev.keycode == KEY_V and cmd_held and not key_ev.alt_pressed:
		handled = _paste_from_clipboard(_canvas.screen_to_world(_canvas.size * 0.5))
	elif key_ev.keycode == KEY_D and cmd_held and not key_ev.alt_pressed:
		handled = _duplicate_selected_cards()
	elif (
		(key_ev.keycode == KEY_DELETE or key_ev.keycode == KEY_BACKSPACE)
		and not cmd_held and not key_ev.alt_pressed
	):
		handled = _delete_selected_items()
	if handled and vp != null:
		vp.set_input_as_handled()


## Handles centralized InputMap actions dispatched from [MainController].
func handle_shortcut_action(action_name: StringName) -> bool:
	if _project.is_empty():
		return false
	var handled: bool = true
	match action_name:
		&"save": _handle_save_shortcut()
		&"new_item":
			_has_pending_add_pos = false
			FocusLifecycleCls.open_modal(
				_image_dialog, _image_dialog.get_line_edit(), _canvas
			)
		&"zoom_in": _canvas.zoom_in()
		&"zoom_out": _canvas.zoom_out()
		&"zoom_reset": _canvas.reset_zoom()
		&"delete_item": handled = _delete_selected_items()
		&"duplicate_item": handled = _duplicate_selected_cards()
		&"cancel_or_clear":
			if (
				not _focused_card_id.is_empty()
				or not _focused_group_id.is_empty()
				or not _selected_cards.is_empty()
				or not _selected_groups.is_empty()
			):
				_clear_selection()
			else:
				handled = false
		_: handled = false
	return handled


## Commits any focused media note edit and persists the active project.
func _handle_save_shortcut() -> void:
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit and _media_list.is_ancestor_of(focus_owner):
		var edit: LineEdit = focus_owner
		edit.text_submitted.emit(edit.text)
	_save_project("")


## Deletes all selected/focused groups (boxes only) and selected/focused [RefImageCard] nodes.
func _delete_selected_items() -> bool:
	var group_targets: Array[Dictionary] = _collect_selected_group_targets()
	var card_targets: Array[Dictionary] = _collect_selected_card_targets()
	if (
		card_targets.is_empty()
		and group_targets.is_empty()
		and not _focused_card_id.is_empty()
		and not _focused_card_ch_id.is_empty()
	):
		card_targets.append({"ch_id": _focused_card_ch_id, "card_id": _focused_card_id})
	elif (
		group_targets.is_empty()
		and card_targets.is_empty()
		and not _focused_group_id.is_empty()
		and not _focused_group_ch_id.is_empty()
	):
		group_targets.append({"ch_id": _focused_group_ch_id, "group_id": _focused_group_id})
	var deleting_group_keys: Dictionary = {}
	for g_target: Dictionary in group_targets:
		var ch_id: String = str(g_target.get("ch_id", ""))
		var g_id: String = str(g_target.get("group_id", ""))
		deleting_group_keys[_make_sel_key(ch_id, g_id)] = true
	var deleting_card_keys: Dictionary = {}
	for target: Dictionary in card_targets:
		var ch_id: String = str(target.get("ch_id", ""))
		var c_id: String = str(target.get("card_id", ""))
		deleting_card_keys[_make_sel_key(ch_id, c_id)] = true
	var restore_target: Control = null
	if not deleting_group_keys.is_empty() and _is_focus_within_group_keys(deleting_group_keys):
		restore_target = _pick_group_delete_focus_target(
			deleting_group_keys, deleting_card_keys
		)
	elif not deleting_card_keys.is_empty() and _is_focus_within_card_keys(deleting_card_keys):
		restore_target = _pick_card_delete_focus_target(deleting_card_keys)
	var deleted_any: bool = false
	for g_target: Dictionary in group_targets:
		if _remove_group_data_and_node(
			str(g_target.get("ch_id", "")), str(g_target.get("group_id", ""))
		):
			deleted_any = true
	for target: Dictionary in card_targets:
		var ch_id: String = str(target.get("ch_id", ""))
		var c_id: String = str(target.get("card_id", ""))
		if _remove_card_data_and_node(ch_id, c_id):
			deleted_any = true
	var note_keys: Array = _selected_notes.keys()
	for nk_var: Variant in note_keys:
		var ninfo_var: Variant = _selected_notes.get(nk_var)
		if ninfo_var is Dictionary:
			var ninfo: Dictionary = ninfo_var
			if _remove_note_data_and_node(
				str(ninfo.get("ch_id", "")), str(ninfo.get("note_id", ""))
			):
				deleted_any = true
	if deleted_any:
		_clear_selection()
		_save_project("Ref Board: Delete Selected")
		if restore_target != null:
			FocusLifecycleCls.focus_control(restore_target)
	return deleted_any


## Duplicates all selected (or focused) [RefImageCard] items with a `+28, +28` world offset.
func _duplicate_selected_cards() -> bool:
	var targets: Array[Dictionary] = _collect_selected_card_targets()
	if (
		targets.is_empty()
		and not _focused_card_id.is_empty()
		and not _focused_card_ch_id.is_empty()
	):
		targets.append({"ch_id": _focused_card_ch_id, "card_id": _focused_card_id})
	if targets.is_empty():
		return false
	var new_selection: Dictionary = {}
	var last_ch_id: String = ""
	var last_card_id: String = ""
	for target: Dictionary in targets:
		var ch_id: String = str(target.get("ch_id", ""))
		var c_id: String = str(target.get("card_id", ""))
		var ch: Dictionary = _find_chapter(ch_id)
		if ch.is_empty():
			continue
		var rb: Dictionary = _get_ref_board(ch)
		var imgs_var: Variant = rb.get("images")
		if not (imgs_var is Array):
			continue
		var imgs: Array = imgs_var
		for item_var: Variant in imgs:
			if not (item_var is Dictionary):
				continue
			var d: Dictionary = item_var
			if str(d.get("id", "")) == c_id:
				var dup: Dictionary = d.duplicate(true)
				var new_id: String = _next_uid("img")
				dup["id"] = new_id
				dup["x"] = float(d.get("x", 0.0)) + DUPLICATE_OFFSET.x
				dup["y"] = float(d.get("y", 0.0)) + DUPLICATE_OFFSET.y
				imgs.append(dup)
				var new_key: String = _make_sel_key(ch_id, new_id)
				new_selection[new_key] = {"ch_id": ch_id, "card_id": new_id}
				last_ch_id = ch_id
				last_card_id = new_id
				break
	if new_selection.is_empty():
		return false
	_selected_groups.clear()
	_selected_cards = new_selection
	_focused_group_ch_id = ""
	_focused_group_id = ""
	_focused_card_ch_id = last_ch_id
	_focused_card_id = last_card_id
	_save_project("Ref Board: Duplicate Card(s)")
	_rebuild_canvas(false)
	var dup_key: String = _make_sel_key(last_ch_id, last_card_id)
	var dup_card_var: Variant = _cards_by_key.get(dup_key)
	if dup_card_var is RefImageCardCls:
		var dup_card: RefImageCardCls = dup_card_var
		FocusLifecycleCls.focus_control(dup_card)
	else:
		FocusLifecycleCls.focus_control(_canvas)
	return true


## Wraps selected cards/notes into a new padded UE4 comment [RefGroupBox] and saves it.
func _group_selected_cards() -> bool:
	var targets: Array[Dictionary] = _collect_selected_card_targets()
	var note_targets: Array[Dictionary] = _collect_selected_note_targets()
	if targets.is_empty() and note_targets.is_empty():
		return false
	var target_ch_id: String = (
		str(targets[0].get("ch_id", "")) if not targets.is_empty()
		else str(note_targets[0].get("ch_id", ""))
	)
	var ch: Dictionary = _find_chapter(target_ch_id)
	if ch.is_empty():
		return false
	var member_ids: Array[String] = []
	var has_bounds: bool = false
	var bounds: Rect2 = Rect2()
	for target: Dictionary in targets:
		if str(target.get("ch_id", "")) != target_ch_id:
			continue
		var c_id: String = str(target.get("card_id", ""))
		var key: String = _make_sel_key(target_ch_id, c_id)
		var card_var: Variant = _cards_by_key.get(key)
		if not (card_var is RefImageCardCls):
			continue
		var card: RefImageCardCls = card_var
		var r: Rect2 = Rect2(card.position, card.size)
		bounds = r if not has_bounds else bounds.merge(r)
		has_bounds = true
		member_ids.append(c_id)
	for ntarget: Dictionary in note_targets:
		if str(ntarget.get("ch_id", "")) != target_ch_id:
			continue
		var n_id: String = str(ntarget.get("note_id", ""))
		var nkey: String = _make_sel_key(target_ch_id, n_id)
		var note_var: Variant = _notes_by_key.get(nkey)
		if not (note_var is RefNoteCardCls):
			continue
		var note: RefNoteCardCls = note_var
		var nr: Rect2 = Rect2(note.position, note.size)
		bounds = nr if not has_bounds else bounds.merge(nr)
		has_bounds = true
	if not has_bounds:
		return false
	var padded_pos: Vector2 = bounds.position - Vector2(GROUP_PAD_SIDE, GROUP_PAD_TOP)
	var padded_sz: Vector2 = Vector2(
		maxf(RefGroupBoxCls.MIN_WIDTH, bounds.size.x + GROUP_PAD_SIDE * 2.0),
		maxf(RefGroupBoxCls.MIN_HEIGHT, bounds.size.y + GROUP_PAD_TOP + GROUP_PAD_BOTTOM)
	)
	var origin: Vector2 = _get_mega_offset(target_ch_id) if _all_chapters_mode else Vector2.ZERO
	var rel_pos: Vector2 = padded_pos - origin
	var members_out: Array = []
	for mid: String in member_ids:
		members_out.append(mid)
	var group_data: Dictionary = {
		"id": _next_uid("grp"),
		"title": Loc.t("ref_group_default_title"),
		"pos": [rel_pos.x, rel_pos.y],
		"size": [padded_sz.x, padded_sz.y],
		"color": RefGroupBoxCls.DEFAULT_COLOR_HEX,
		"member_ids": members_out
	}
	var rb: Dictionary = _get_ref_board(ch)
	var groups_var: Variant = rb.get("groups")
	var groups: Array = groups_var if groups_var is Array else []
	rb["groups"] = groups
	groups.append(group_data)
	var box: RefGroupBoxCls = _spawn_single_group(target_ch_id, group_data, origin)
	_selected_groups.clear()
	_selected_groups[_make_sel_key(target_ch_id, box.group_id)] = {
		"ch_id": target_ch_id, "group_id": box.group_id
	}
	_focused_card_ch_id = ""
	_focused_card_id = ""
	_focused_group_ch_id = target_ch_id
	_focused_group_id = box.group_id
	_sync_selection_visuals()
	_empty_hint.visible = false
	_save_project("Ref Board: Create Group")
	FocusLifecycleCls.focus_control(box)
	return true


## Pastes clipboard image data (saved as PNG under project media) or image file paths.
func _paste_from_clipboard(world_pos: Vector2) -> bool:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return false
	var target_ch: String = _resolve_drop_chapter_id(world_pos.x)
	if target_ch.is_empty():
		return false
	if DisplayServer.clipboard_has_image():
		var img: Image = DisplayServer.clipboard_get_image()
		if img != null and not img.is_empty():
			var dir_virtual: String = "%s/%s" % [DataStore.PROJECT_MEDIA_DIR, pid]
			var abs_dir: String = ProjectSettings.globalize_path(dir_virtual)
			DirAccess.make_dir_recursive_absolute(abs_dir)
			var fname: String = _media_loader.reserve_unique_filename(
				abs_dir, "paste_%d.png" % int(Time.get_unix_time_from_system())
			)
			var abs_dest: String = abs_dir.path_join(fname)
			if img.save_png(abs_dest) == OK:
				var pasted_paths: Array[String] = [dir_virtual.path_join(fname)]
				_add_images_to_chapter(target_ch, pasted_paths, world_pos)
				return true
	var clip_txt: String = DisplayServer.clipboard_get()
	if clip_txt.strip_edges().is_empty():
		return false
	var path_list: Array[String] = _extract_image_paths_from_text(clip_txt)
	if path_list.is_empty():
		return false
	_add_images_to_chapter(target_ch, path_list, world_pos)
	return true


## Parses valid existing OS image file paths from newline-separated clipboard text.
func _extract_image_paths_from_text(raw_text: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in raw_text.split("\n", false):
		var clean: String = line.strip_edges().trim_prefix("\"").trim_suffix("\"")
		if clean.begins_with("file://"):
			clean = clean.substr(7).uri_decode()
		if clean.is_empty():
			continue
		var ext: String = clean.get_extension().to_lower()
		if IMAGE_EXTS.has(ext) and FileAccess.file_exists(clean):
			out.append(clean)
	return out


## Verifies mandatory `@onready` node references.
func _verify_invariants() -> void:
	assert(_chapter_opt != null)
	assert(_all_chapters_btn != null)
	assert(_add_images_btn != null)
	assert(_add_note_btn != null)
	assert(_group_selected_btn != null)
	assert(_rescan_copy_btn != null)
	assert(_fit_btn != null)
	assert(_reset_zoom_btn != null)
	assert(_zoom_lbl != null)
	assert(_copy_local_chk != null)
	assert(_media_hdr != null)
	assert(_filter_all_btn != null)
	assert(_filter_video_btn != null)
	assert(_filter_audio_btn != null)
	assert(_filter_links_btn != null)
	assert(_add_media_btn != null)
	assert(_add_link_btn != null)
	assert(_media_list != null)
	assert(_canvas != null)
	assert(_empty_hint != null)
	assert(_image_dialog != null)
	assert(_media_dialog != null)
	assert(_rescan_dir_dialog != null)


## Configures extension filters on the image and media file picker dialogs.
func _configure_dialogs() -> void:
	_image_dialog.filters = PackedStringArray([
		"*.png,*.jpg,*.jpeg,*.webp,*.bmp,*.svg ; Images"
	])
	_media_dialog.filters = PackedStringArray([
		"*.mp4,*.mkv,*.webm,*.mov,*.avi,*.wav,*.mp3,*.ogg,*.flac,*.m4a ; Video & Audio",
		"*.mp4,*.mkv,*.webm,*.mov,*.avi ; Video",
		"*.wav,*.mp3,*.ogg,*.flac,*.m4a ; Audio"
	])


## Builds the right-click context [PopupMenu] once during initialization.
func _build_context_menu() -> void:
	_context_menu = PopupMenu.new()
	_context_menu.name = "CanvasContextMenu"
	_context_menu.id_pressed.connect(_on_context_menu_id_pressed)
	add_child(_context_menu)


## Connects UI controls, canvas events, global [Events], and window drop signal.
func _connect_signals() -> void:
	_chapter_opt.item_selected.connect(_on_chapter_selected)
	ThemeBuilder.bind_option_tooltip(_chapter_opt)
	_all_chapters_btn.toggled.connect(_on_all_chapters_toggled)
	_add_images_btn.pressed.connect(func() -> void:
		_has_pending_add_pos = false
		FocusLifecycleCls.open_modal(
			_image_dialog, _image_dialog.get_line_edit(), _add_images_btn
		)
	)
	_add_note_btn.pressed.connect(_on_add_note_pressed)
	_group_selected_btn.pressed.connect(func() -> void: _group_selected_cards())
	_rescan_copy_btn.pressed.connect(_on_rescan_copy_pressed)
	_fit_btn.pressed.connect(_on_fit_pressed)
	_reset_zoom_btn.pressed.connect(_on_reset_zoom_pressed)
	_filter_all_btn.pressed.connect(func() -> void: _set_media_filter("all"))
	_filter_video_btn.pressed.connect(func() -> void: _set_media_filter("video"))
	_filter_audio_btn.pressed.connect(func() -> void: _set_media_filter("audio"))
	_filter_links_btn.pressed.connect(func() -> void: _set_media_filter("links"))
	_add_media_btn.pressed.connect(func() -> void:
		FocusLifecycleCls.open_modal(
			_media_dialog, _media_dialog.get_line_edit(), _add_media_btn
		)
	)
	_add_link_btn.pressed.connect(_on_add_link_pressed)
	_image_dialog.files_selected.connect(_on_images_selected)
	_media_dialog.files_selected.connect(_on_media_selected)
	_rescan_dir_dialog.dir_selected.connect(_on_rescan_dir_selected)
	_canvas.view_changed.connect(_on_canvas_view_changed)
	_canvas.zoom_display_changed.connect(func(_z: float) -> void: _update_zoom_label())
	_canvas.marquee_selected.connect(_on_canvas_marquee_selected)
	_canvas.context_menu_requested.connect(_on_canvas_context_menu)
	_canvas.add_image_requested.connect(_on_canvas_add_image_requested)
	Events.project_opened.connect(_on_project_opened)
	Events.project_structure_changed.connect(_on_project_structure_changed)
	Events.active_chapter_changed.connect(_on_active_chapter_changed)
	Events.flush_pending_edits_requested.connect(_on_flush_pending_edits_requested)
	Events.language_changed.connect(_on_language_changed)
	var win: Window = get_window()
	if win != null:
		win.files_dropped.connect(_on_files_dropped)


## Updates all chrome labels, buttons, tooltips, and optionally child cards for active language.
func _apply_locale(rebuild_children: bool = true) -> void:
	_locale_refresh_count += 1
	_all_chapters_btn.text = Loc.t("ref_all_chapters_btn")
	_all_chapters_btn.tooltip_text = Loc.t("ref_all_chapters_tip")
	_add_images_btn.text = Loc.t("ref_add_images_btn")
	_add_note_btn.text = _loc_t("ref_add_note_btn", "+ Note")
	_group_selected_btn.text = _loc_t("ref_group_btn", "Group (C)")
	_rescan_copy_btn.text = _loc_t("ref_rescan_copy_btn", "Rescan & Copy")
	_fit_btn.text = Loc.t("ref_fit_btn")
	_reset_zoom_btn.text = Loc.t("ref_reset_zoom_btn")
	_copy_local_chk.text = Loc.t("ref_copy_local_chk")
	_media_hdr.text = Loc.t("ref_media_hdr")
	_filter_all_btn.text = Loc.t("ref_filter_all")
	_filter_video_btn.text = Loc.t("ref_filter_video")
	_filter_audio_btn.text = Loc.t("ref_filter_audio")
	_filter_links_btn.text = _loc_t("ref_filter_links", "Links")
	_add_media_btn.text = Loc.t("ref_add_media_btn")
	_add_link_btn.text = _loc_t("ref_add_link_btn", "+ Add Link")
	_empty_hint.text = Loc.t("ref_drop_hint")
	_image_dialog.title = Loc.t("ref_image_dialog_title")
	_image_dialog.ok_button_text = Loc.t("ref_image_dialog_ok")
	_media_dialog.title = Loc.t("ref_media_dialog_title")
	_media_dialog.ok_button_text = Loc.t("ref_media_dialog_ok")
	_rescan_dir_dialog.title = _loc_t(
		"ref_rescan_dialog_title", "Pick Folder to Re-link Missing Files"
	)
	_update_zoom_label()
	if not rebuild_children:
		return
	for child: Node in _canvas.get_world_node().get_children():
		if child is RefImageCardCls:
			var card: RefImageCardCls = child
			card.refresh_locale()
		elif child is RefNoteCardCls:
			var note: RefNoteCardCls = child
			note.refresh_locale()
		elif child is RefGroupBoxCls:
			var grp: RefGroupBoxCls = child
			grp.refresh_locale()
	if _media_list != null:
		_rebuild_media_list()


## Loads the currently active project from [DataStore] and refreshes all views.
func _load_active_project() -> void:
	var pid: String = DataStore.active_project_id
	_project = DataStore.load_project(pid) if not pid.is_empty() else {}
	_refresh_all(true)


## Rebuilds chapter selector, canvas contents, media list, and toolbar enabled state.
func _refresh_all(apply_saved_view: bool) -> void:
	_refresh_count += 1
	var has_proj: bool = not _project.is_empty()
	_chapter_opt.disabled = not has_proj
	_all_chapters_btn.disabled = not has_proj
	_add_images_btn.disabled = not has_proj
	_add_note_btn.disabled = not has_proj
	_rescan_copy_btn.disabled = not has_proj
	_add_media_btn.disabled = not has_proj
	_add_link_btn.disabled = not has_proj
	_fit_btn.disabled = not has_proj
	_reset_zoom_btn.disabled = not has_proj
	_populate_chapter_selector()
	_rebuild_canvas(apply_saved_view)
	_rebuild_media_list()
	_update_filter_buttons()
	_update_group_button_state()
	_update_zoom_label()


## Populates the chapter dropdown matching `_project["chapters"]` and active chapter.
func _populate_chapter_selector() -> void:
	_suppress_ui_events = true
	_chapter_opt.clear()
	var chapters: Array = _get_chapters()
	var active_id: String = str(_project.get("active_chapter_id", ""))
	var sel_idx: int = 0
	for i: int in range(chapters.size()):
		var ch_var: Variant = chapters[i]
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		var ch_title: String = str(ch.get("title", Loc.t("chapter_num_fmt") % (i + 1)))
		_chapter_opt.add_item(ch_title)
		_chapter_opt.set_item_metadata(_chapter_opt.item_count - 1, ch_id)
		if ch_id == active_id:
			sel_idx = _chapter_opt.item_count - 1
	if _chapter_opt.item_count > 0:
		_chapter_opt.select(sel_idx)
	ThemeBuilder.sync_option_tooltip(_chapter_opt)
	_suppress_ui_events = false


## Rebuilds image cards, group boxes, and optional chapter frames inside `_canvas`.
func _rebuild_canvas(apply_saved_view: bool) -> void:
	_canvas_generation = _media_loader.bump_generation()
	_canvas.clear_world()
	_mega_offsets.clear()
	_mega_frames.clear()
	_cards_by_key.clear()
	_groups_by_key.clear()
	_notes_by_key.clear()
	_active_drag_group_key = ""
	_active_drag_group_card_keys.clear()
	if _project.is_empty():
		_empty_hint.visible = true
		return
	var total_cards: int = 0
	if _all_chapters_mode:
		total_cards = _build_mega_board()
		if apply_saved_view:
			_canvas.call_deferred(&"fit_all")
	else:
		var active_ch: Dictionary = ProjectSchemaCls.get_active_chapter(_project)
		if not active_ch.is_empty():
			var rb: Dictionary = _get_ref_board(active_ch)
			_spawn_chapter_groups(active_ch, Vector2.ZERO)
			total_cards += _spawn_chapter_cards(active_ch, Vector2.ZERO, false)
			total_cards += _spawn_chapter_notes(active_ch, Vector2.ZERO)
			if apply_saved_view:
				var off_vec: Vector2 = _parse_offset(rb.get("view_offset"))
				var z_val: float = float(rb.get("zoom", 1.0))
				_canvas.set_view(off_vec, z_val)
	_prune_missing_selection_keys()
	_sync_selection_visuals()
	_empty_hint.visible = (total_cards == 0)
	if _media_loader.has_pending_work():
		set_process(true)


## Builds side-by-side labeled chapter frame regions and spawns every chapter's cards.
func _build_mega_board() -> int:
	var chapters: Array = _get_chapters()
	var active_id: String = str(_project.get("active_chapter_id", ""))
	var total_cards: int = 0
	var world: Control = _canvas.get_world_node()
	for i: int in range(chapters.size()):
		var ch_var: Variant = chapters[i]
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		var ch_num: int = maxi(1, int(ch.get("chapter_num", i + 1)))
		var ch_title: String = str(ch.get("title", "Chapter %d" % ch_num))
		var frame_x: float = float(i) * MEGA_FRAME_STRIDE
		var origin: Vector2 = Vector2(frame_x + MEGA_PAD, MEGA_HEADER_H + MEGA_PAD)
		_mega_offsets[ch_id] = origin
		var frame_h: float = _compute_chapter_frame_height(ch)
		var frame: PanelContainer = _make_chapter_frame(
			"Ch %d — %s" % [ch_num, ch_title],
			Vector2(frame_x, 0.0),
			Vector2(MEGA_FRAME_WIDTH, frame_h),
			ch_id == active_id
		)
		world.add_child(frame)
		_mega_frames[ch_id] = frame
		_spawn_chapter_groups(ch, origin)
		total_cards += _spawn_chapter_cards(ch, origin, true)
		total_cards += _spawn_chapter_notes(ch, origin)
	return total_cards


## Creates a non-blocking visual frame panel representing one chapter on the Mega-Board.
func _make_chapter_frame(
	title_text: String, pos: Vector2, sz: Vector2, is_active: bool
) -> PanelContainer:
	var frame: PanelContainer = PanelContainer.new()
	frame.position = pos
	frame.size = sz
	frame.z_index = -2
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var border_col: Color = ThemeBuilderCls.ACCENT if is_active else ThemeBuilderCls.BORDER
	var box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		Color(0.086, 0.102, 0.125, 0.42), border_col, 8, 12, 8
	)
	box.border_width_left = 2 if is_active else 1
	box.border_width_top = 2 if is_active else 1
	box.border_width_right = 2 if is_active else 1
	box.border_width_bottom = 2 if is_active else 1
	frame.add_theme_stylebox_override(&"panel", box)
	var lbl: Label = Label.new()
	lbl.text = title_text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override(&"font_size", 18)
	lbl.add_theme_color_override(
		&"font_color", ThemeBuilderCls.ACCENT if is_active else ThemeBuilderCls.TEXT_PRIMARY
	)
	lbl.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.add_child(lbl)
	return frame


## Computes a Mega-Board frame height tall enough to enclose all images in `ch`.
func _compute_chapter_frame_height(ch: Dictionary) -> float:
	var rb: Dictionary = _get_ref_board(ch)
	var imgs_var: Variant = rb.get("images")
	var imgs: Array = imgs_var if imgs_var is Array else []
	var max_y: float = MEGA_FRAME_MIN_HEIGHT
	for item_var: Variant in imgs:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		var bottom: float = (
			MEGA_HEADER_H + MEGA_PAD + float(d.get("y", 0.0)) + maxf(200.0, float(d.get("h", 0.0)))
			+ MEGA_PAD
		)
		max_y = maxf(max_y, bottom)
	return max_y


## Spawns [RefGroupBox] nodes for every comment group inside `ch`'s ref board.
func _spawn_chapter_groups(ch: Dictionary, origin: Vector2) -> int:
	var rb: Dictionary = _get_ref_board(ch)
	var groups_var: Variant = rb.get("groups")
	if not (groups_var is Array):
		return 0
	var ch_id: String = str(ch.get("id", ""))
	var groups: Array = groups_var
	var count: int = 0
	for item_var: Variant in groups:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		if str(d.get("id", "")).strip_edges().is_empty():
			continue
		_spawn_single_group(ch_id, d, origin)
		count += 1
	return count


## Instantiates one [RefGroupBox], registers it, and connects move/edit/delete/select signals.
func _spawn_single_group(ch_id: String, d: Dictionary, origin: Vector2) -> RefGroupBoxCls:
	var box: RefGroupBoxCls = RefGroupBoxCls.new()
	box.setup(ch_id, d, origin, Callable(_canvas, &"get_zoom"))
	box.group_moved.connect(_on_group_moved.bind(ch_id))
	box.group_changed.connect(_on_group_changed.bind(ch_id))
	box.group_nudged.connect(_on_group_nudged.bind(ch_id))
	box.group_deleted.connect(_on_group_deleted.bind(ch_id))
	box.group_selected.connect(_on_group_selected.bind(ch_id))
	box.group_focused.connect(_on_group_focused.bind(ch_id))
	box.group_context_menu_requested.connect(_on_group_context_menu_requested.bind(ch_id))
	_canvas.get_world_node().add_child(box)
	_groups_by_key[_make_sel_key(ch_id, box.group_id)] = box
	return box


## Spawns [RefImageCard] nodes for every image dict inside `ch`'s ref board.
func _spawn_chapter_cards(ch: Dictionary, origin: Vector2, show_tag: bool) -> int:
	var rb: Dictionary = _get_ref_board(ch)
	var imgs_var: Variant = rb.get("images")
	if not (imgs_var is Array):
		return 0
	var ch_id: String = str(ch.get("id", ""))
	var ch_num: int = maxi(1, int(ch.get("chapter_num", 1)))
	var ch_tag: String = "Ch %d" % ch_num
	var imgs: Array = imgs_var
	var count: int = 0
	for item_var: Variant in imgs:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		_spawn_single_card(ch_id, ch_tag, d, origin, show_tag)
		count += 1
	return count


## Instantiates one [RefImageCard], attaches it to `_canvas`, and queues async decode/stat.
func _spawn_single_card(
	ch_id: String, ch_tag: String, d: Dictionary, origin: Vector2, show_tag: bool
) -> RefImageCardCls:
	var card: RefImageCardCls = RefImageCardCls.new()
	var pos: Vector2 = origin + Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	var sz: Vector2 = Vector2(float(d.get("w", 0.0)), float(d.get("h", 0.0)))
	card.setup(
		ch_id, str(d.get("id", "")), str(d.get("path", "")), str(d.get("label", "")),
		pos, sz, Callable(_canvas, &"get_zoom"), ch_tag, show_tag
	)
	card.card_changed.connect(_on_card_changed)
	card.card_nudged.connect(_on_card_nudged)
	card.card_deleted.connect(_on_card_deleted)
	card.card_focused.connect(_on_card_focused.bind(ch_id))
	card.card_clicked.connect(_on_card_clicked.bind(ch_id))
	card.card_drag_delta.connect(_on_card_drag_delta.bind(ch_id))
	card.card_context_menu_requested.connect(_on_card_context_menu_requested.bind(ch_id))
	_canvas.get_world_node().add_child(card)
	_cards_by_key[_make_sel_key(ch_id, card.card_id)] = card
	if _media_loader.enqueue_card_load(card, _canvas_generation):
		set_process(true)
	return card


## Expands Mega-Board chapter frame height if a newly decoded card grows past frame bottom.
func _on_card_texture_loaded(card: RefImageCardCls) -> void:
	if _all_chapters_mode:
		_update_mega_frame_height(card.chapter_id, card.position.y + card.size.y + MEGA_PAD)


## Applies completed background file copies to `_project` and live UI controls.
func _drain_copy_results() -> void:
	if _structure_dirty:
		var pid: String = DataStore.active_project_id
		_project = DataStore.load_project(pid) if not pid.is_empty() else {}
		if is_visible_in_tree():
			_structure_dirty = false
	var flags: Dictionary = _media_loader.drain_completed_copies(
		_project, DataStore.active_project_id, _canvas.get_world_node()
	)
	if bool(flags.get("media_updated", false)):
		_rebuild_media_list()
	if bool(flags.get("any_updated", false)):
		_save_project("")


## Expands a Mega-Board chapter frame height if newly added or resized cards extend below it.
func _update_mega_frame_height(ch_id: String, min_bottom: float = 0.0) -> void:
	var frame_var: Variant = _mega_frames.get(ch_id)
	if not (frame_var is PanelContainer):
		return
	var frame: PanelContainer = frame_var
	if not is_instance_valid(frame):
		return
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return
	var target_h: float = maxf(_compute_chapter_frame_height(ch), min_bottom)
	if target_h > frame.size.y:
		frame.size = Vector2(frame.size.x, target_h)


## Rebuilds the scrollable left sidebar list of external video/audio references.
func _rebuild_media_list() -> void:
	var focus_state: Dictionary = FocusLifecycleCls.capture_list_focus(_media_list)
	for child: Node in _media_list.get_children():
		_media_list.remove_child(child)
		child.queue_free()
	if _project.is_empty():
		FocusLifecycleCls.restore_list_focus(_media_list, focus_state, _add_media_btn)
		return
	var shown: int = 0
	var source_chapters: Array = (
		_get_chapters() if _all_chapters_mode
		else [ProjectSchemaCls.get_active_chapter(_project)]
	)
	for ch_var: Variant in source_chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		if ch.is_empty():
			continue
		var ch_id: String = str(ch.get("id", ""))
		var ch_tag: String = "Ch %d" % maxi(1, int(ch.get("chapter_num", 1)))
		var rb: Dictionary = _get_ref_board(ch)
		var refs_var: Variant = rb.get("media_refs")
		if _media_filter != "links" and refs_var is Array:
			var refs: Array = refs_var
			for m_var: Variant in refs:
				if not (m_var is Dictionary):
					continue
				var m: Dictionary = m_var
				var kind: String = str(m.get("kind", "video")).to_lower()
				if _media_filter != "all" and kind != _media_filter:
					continue
				_media_list.add_child(_build_media_row(ch_id, ch_tag, m, _all_chapters_mode))
				shown += 1
		if _media_filter == "all" or _media_filter == "links":
			var links_var: Variant = rb.get("links")
			if links_var is Array:
				var links: Array = links_var
				for l_var: Variant in links:
					if not (l_var is Dictionary):
						continue
					var lk: Dictionary = l_var
					_media_list.add_child(_build_link_row(ch_id, ch_tag, lk, _all_chapters_mode))
					shown += 1
	if shown == 0:
		var empty_lbl: Label = Label.new()
		empty_lbl.text = (
			_loc_t("ref_no_links_refs", "No links yet. Use + Add Link.")
			if _media_filter == "links"
			else Loc.t("ref_no_media_refs")
		)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_color_override(&"font_color", ThemeBuilderCls.TEXT_MUTED)
		empty_lbl.add_theme_font_size_override(&"font_size", 12)
		_media_list.add_child(empty_lbl)
	FocusLifecycleCls.restore_list_focus(_media_list, focus_state, _add_media_btn)


## Builds one media reference card row with badge, OS-player title button, note, and red delete.
func _build_media_row(
	ch_id: String, ch_tag: String, m: Dictionary, show_tag: bool
) -> PanelContainer:
	var m_id: String = str(m.get("id", ""))
	var item_key: String = "%s:%s" % [ch_id, m_id]
	var kind: String = str(m.get("kind", "video")).to_lower()
	var path: String = str(m.get("path", ""))
	var title: String = str(m.get("title", path.get_file()))
	var note: String = str(m.get("note", ""))

	var row_panel: PanelContainer = PanelContainer.new()
	var box: StyleBoxFlat = ThemeBuilderCls.make_flat_box(
		ThemeBuilderCls.BG_BASE, ThemeBuilderCls.BORDER, 4, 6, 6
	)
	row_panel.add_theme_stylebox_override(&"panel", box)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 4)
	row_panel.add_child(vbox)

	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 4)
	vbox.add_child(top)

	var badge: Label = Label.new()
	badge.text = Loc.t("ref_badge_aud") if kind == "audio" else Loc.t("ref_badge_vid")
	var badge_bg: Color = BADGE_AUD_BG if kind == "audio" else BADGE_VID_BG
	badge.add_theme_stylebox_override(
		&"normal", ThemeBuilderCls.make_flat_box(badge_bg, badge_bg, 3, 5, 1)
	)
	badge.add_theme_font_size_override(&"font_size", 12)
	badge.add_theme_color_override(&"font_color", Color.WHITE)
	top.add_child(badge)

	var title_btn: Button = Button.new()
	title_btn.text = title
	title_btn.tooltip_text = "%s\n%s" % [Loc.t("ref_open_external_tip"), path]
	title_btn.disabled = not SafeLauncherCls.is_valid_media_path(
		path, SafeLauncherCls.MEDIA_EXTS, false, true
	)
	title_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_btn.clip_text = true
	title_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_btn.add_theme_font_size_override(&"font_size", 12)
	title_btn.pressed.connect(func() -> void: _open_media_external(path))
	FocusLifecycleCls.tag_list_control(title_btn, item_key, "open")
	top.add_child(title_btn)

	if show_tag:
		var pill: Label = Label.new()
		pill.text = ch_tag
		pill.add_theme_stylebox_override(
			&"normal",
			ThemeBuilderCls.make_flat_box(
				Color(0.18, 0.28, 0.48, 0.9), ThemeBuilderCls.ACCENT, 3, 4, 1
			)
		)
		pill.add_theme_font_size_override(&"font_size", 12)
		pill.add_theme_color_override(&"font_color", Color.WHITE)
		top.add_child(pill)

	var del_btn: Button = Button.new()
	del_btn.text = "✕"
	del_btn.custom_minimum_size = Vector2(24.0, 22.0)
	del_btn.tooltip_text = Loc.t("delete_btn")
	RefImageCardCls.apply_delete_style(del_btn)
	del_btn.pressed.connect(func() -> void: _on_media_deleted(ch_id, m_id))
	FocusLifecycleCls.tag_list_control(del_btn, item_key, "delete")
	top.add_child(del_btn)

	var note_edit: LineEdit = LineEdit.new()
	note_edit.text = note
	note_edit.placeholder_text = Loc.t("ref_short_note_ph")
	note_edit.add_theme_font_size_override(&"font_size", 12)
	note_edit.text_submitted.connect(
		func(new_txt: String) -> void: _on_media_note_committed(ch_id, m_id, new_txt)
	)
	note_edit.focus_exited.connect(
		func() -> void: _on_media_note_committed(ch_id, m_id, note_edit.text)
	)
	FocusLifecycleCls.tag_list_control(note_edit, item_key, "note")
	vbox.add_child(note_edit)
	return row_panel


## Imports image paths into a target chapter starting at `world_pos` without rebuilding canvas.
func _add_images_to_chapter(ch_id: String, paths: Array[String], world_pos: Vector2) -> void:
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty() or paths.is_empty():
		return
	var rb: Dictionary = _get_ref_board(ch)
	var imgs_var: Variant = rb.get("images")
	var imgs: Array = imgs_var if imgs_var is Array else []
	rb["images"] = imgs
	var origin: Vector2 = _get_mega_offset(ch_id) if _all_chapters_mode else Vector2.ZERO
	var rel_start: Vector2 = world_pos - origin
	var ch_tag: String = "Ch %d" % maxi(1, int(ch.get("chapter_num", 1)))
	var active_id: String = str(_project.get("active_chapter_id", ""))
	var show_on_canvas: bool = _all_chapters_mode or ch_id == active_id
	var max_bottom: float = 0.0
	for i: int in range(paths.size()):
		var item_id: String = _next_uid("img")
		var stored_path: String = _maybe_copy_to_project(paths[i], ch_id, item_id, "image")
		var pos: Vector2 = rel_start + Vector2(float(i) * 28.0, float(i) * 28.0)
		var entry: Dictionary = {
			"id": item_id, "path": stored_path, "label": stored_path.get_file(),
			"x": pos.x, "y": pos.y, "w": 0.0, "h": 0.0
		}
		imgs.append(entry)
		if show_on_canvas:
			var card: RefImageCardCls = _spawn_single_card(
				ch_id, ch_tag, entry, origin, _all_chapters_mode
			)
			max_bottom = maxf(max_bottom, card.position.y + card.size.y + MEGA_PAD)
	if show_on_canvas:
		_empty_hint.visible = false
		if _all_chapters_mode:
			_update_mega_frame_height(ch_id, max_bottom)
	_save_project("Ref Board: Add Images")


## Imports video/audio paths into the specified chapter's `media_refs` list.
func _add_media_to_chapter(ch_id: String, paths: Array[String]) -> void:
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty() or paths.is_empty():
		return
	var rb: Dictionary = _get_ref_board(ch)
	var refs_var: Variant = rb.get("media_refs")
	var refs: Array = refs_var if refs_var is Array else []
	rb["media_refs"] = refs
	for raw_path: String in paths:
		var ext: String = raw_path.get_extension().to_lower()
		var kind: String = "audio" if AUDIO_EXTS.has(ext) else "video"
		var item_id: String = _next_uid("med")
		var stored_path: String = _maybe_copy_to_project(raw_path, ch_id, item_id, "media")
		refs.append({
			"id": item_id,
			"kind": kind,
			"path": stored_path,
			"title": stored_path.get_file(),
			"note": ""
		})
	_save_project("Ref Board: Add Media")
	call_deferred(&"_rebuild_media_list")


## Reserves a collision-free project media path and copies asynchronously on WorkerThreadPool.
func _maybe_copy_to_project(
	src_path: String, ch_id: String, item_id: String, item_kind: String
) -> String:
	if not _copy_local_chk.button_pressed:
		return src_path
	var res: Dictionary = _media_loader.queue_project_media_copy(
		src_path, DataStore.active_project_id, DataStore.PROJECT_MEDIA_DIR, ch_id, item_id, item_kind
	)
	if bool(res.get("queued", false)):
		set_process(true)
	return str(res.get("path", src_path))


## Resolves the target chapter ID for a canvas world drop X coordinate.
func _resolve_drop_chapter_id(world_x: float) -> String:
	if not _all_chapters_mode:
		return str(ProjectSchemaCls.get_active_chapter(_project).get("id", ""))
	var chapters: Array = _get_chapters()
	if chapters.is_empty():
		return ""
	var idx: int = clampi(int(floor(world_x / MEGA_FRAME_STRIDE)), 0, chapters.size() - 1)
	var ch_var: Variant = chapters[idx]
	if ch_var is Dictionary:
		var ch_d: Dictionary = ch_var
		return str(ch_d.get("id", ""))
	return ""


## Opens a media reference file in the OS default media player.
func _open_media_external(path: String) -> void:
	SafeLauncherCls.open_media_file(path, SafeLauncherCls.MEDIA_EXTS, true)


## Persists `_project` via [DataStore.save_project] tagged with `"ref_board"`.
func _save_project(history_label: String) -> void:
	_cancel_pending_card_save()
	_pending_view_save = false
	_pending_view_project_id = ""
	if _view_save_timer != null:
		_view_save_timer.stop()
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	DataStore.save_project(pid, _project, history_label, "ref_board")


## Clears pending debounced card/group nudge save state and stops `_card_save_timer`.
func _cancel_pending_card_save() -> void:
	_pending_card_save = false
	_pending_card_project_id = ""
	_pending_nudge_history_label = "Ref Board: Move Card"
	_active_drag_group_key = ""
	_active_drag_group_card_keys.clear()
	if _card_save_timer != null:
		_card_save_timer.stop()


## Schedules a debounced project save for rapid keyboard card or group nudges/resizes.
func _schedule_debounced_board_save(history_label: String) -> void:
	var pid: String = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	_pending_card_save = true
	_pending_card_project_id = pid
	_pending_nudge_history_label = history_label
	if _card_save_timer != null and is_inside_tree():
		_card_save_timer.start()
	else:
		_flush_pending_card_save()


## Flushes any debounced card/group nudge/resize changes to disk immediately.
func _flush_pending_card_save() -> void:
	if not _pending_card_save:
		return
	var pid: String = _pending_card_project_id
	var history_label: String = _pending_nudge_history_label
	_cancel_pending_card_save()
	if _pending_view_project_id.is_empty() or _pending_view_project_id == pid:
		_pending_view_save = false
		_pending_view_project_id = ""
		if _view_save_timer != null:
			_view_save_timer.stop()
	if pid.is_empty():
		pid = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	DataStore.save_project(pid, _project, history_label, "ref_board")


## Flushes any debounced pan/zoom view state to disk immediately.
func _flush_pending_view_save() -> void:
	if not _pending_view_save:
		return
	var pid: String = _pending_view_project_id
	_pending_view_save = false
	_pending_view_project_id = ""
	if _view_save_timer != null:
		_view_save_timer.stop()
	if pid.is_empty():
		pid = DataStore.active_project_id
	if pid.is_empty() or _project.is_empty():
		return
	DataStore.save_project(pid, _project, "", "ref_board")


## Flushes pending debounced card and view saves before cross-tab operations.
func _on_flush_pending_edits_requested() -> void:
	_flush_pending_card_save()
	_flush_pending_view_save()


## Updates the zoom readout label to reflect the current canvas zoom percentage.
func _update_zoom_label() -> void:
	_zoom_lbl.text = "%d%%" % roundi(_canvas.get_zoom() * 100.0)


## Updates pressed state on the `All` / `Video` / `Audio` / `Links` filter toggle buttons.
func _update_filter_buttons() -> void:
	_filter_all_btn.set_pressed_no_signal(_media_filter == "all")
	_filter_video_btn.set_pressed_no_signal(_media_filter == "video")
	_filter_audio_btn.set_pressed_no_signal(_media_filter == "audio")
	_filter_links_btn.set_pressed_no_signal(_media_filter == "links")


## Enables the toolbar Group (C) button when at least one card or note is selected.
func _update_group_button_state() -> void:
	if _group_selected_btn == null:
		return
	var has_sel: bool = not _selected_cards.is_empty() or not _selected_notes.is_empty()
	_group_selected_btn.disabled = not has_sel or _project.is_empty()


## Switches active media filter and rebuilds the left reference list.
func _set_media_filter(filter_name: String) -> void:
	_media_filter = filter_name
	_update_filter_buttons()
	_rebuild_media_list()


## Returns `_project["chapters"]` array safely.
func _get_chapters() -> Array:
	var ch_var: Variant = _project.get("chapters")
	return ch_var if ch_var is Array else []


## Finds and returns the chapter dictionary matching `ch_id`, or `{}`.
func _find_chapter(ch_id: String) -> Dictionary:
	var idx: int = ProjectSchemaCls.find_chapter_index(_project, ch_id)
	if idx < 0:
		return {}
	var ch_var: Variant = _get_chapters()[idx]
	return ch_var if ch_var is Dictionary else {}


## Returns (and initializes if missing) a chapter's `ref_board` dictionary.
func _get_ref_board(ch: Dictionary) -> Dictionary:
	var rb_var: Variant = ch.get("ref_board")
	if rb_var is Dictionary:
		return rb_var
	var fresh: Dictionary = ProjectSchemaCls.make_default_ref_board()
	ch["ref_board"] = fresh
	return fresh


## Returns the cached Mega-Board world offset for `ch_id`.
func _get_mega_offset(ch_id: String) -> Vector2:
	var off_var: Variant = _mega_offsets.get(ch_id)
	if off_var is Vector2:
		var off_vec: Vector2 = off_var
		return off_vec
	return Vector2.ZERO


## Converts a saved `[x, y]` array into a [Vector2].
func _parse_offset(off_var: Variant) -> Vector2:
	if off_var is Array:
		var arr: Array = off_var
		if arr.size() >= 2:
			return Vector2(float(arr[0]), float(arr[1]))
	return Vector2.ZERO


## Generates a collision-safe ID for newly added images, groups, or media references.
func _next_uid(prefix: String) -> String:
	_uid_counter += 1
	return "%s_%d_%d" % [prefix, int(Time.get_unix_time_from_system()), _uid_counter]


## Builds the composite dictionary key identifying a card or group in a chapter.
func _make_sel_key(ch_id: String, item_id: String) -> String:
	return "%s::%s" % [ch_id, item_id]


## Clears card/note/group selections and focused item state, refreshing borders.
func _clear_selection() -> void:
	_selected_cards.clear()
	_selected_notes.clear()
	_selected_groups.clear()
	_focused_card_ch_id = ""
	_focused_card_id = ""
	_focused_group_ch_id = ""
	_focused_group_id = ""
	_sync_selection_visuals()


## Drops stale selection keys pointing at nodes no longer present on the canvas.
func _prune_missing_selection_keys() -> void:
	for ck_var: Variant in _selected_cards.keys():
		if not _cards_by_key.has(ck_var):
			_selected_cards.erase(ck_var)
	for nk_var: Variant in _selected_notes.keys():
		if not _notes_by_key.has(nk_var):
			_selected_notes.erase(nk_var)
	for gk_var: Variant in _selected_groups.keys():
		if not _groups_by_key.has(gk_var):
			_selected_groups.erase(gk_var)


## Synchronizes `is_selected` visual border flags on all live cards, notes, and group boxes.
func _sync_selection_visuals() -> void:
	for ck_var: Variant in _cards_by_key.keys():
		var card_var: Variant = _cards_by_key.get(ck_var)
		if card_var is RefImageCardCls:
			var card: RefImageCardCls = card_var
			if is_instance_valid(card):
				card.set_selected(_selected_cards.has(ck_var))
	for nk_var: Variant in _notes_by_key.keys():
		var note_var: Variant = _notes_by_key.get(nk_var)
		if note_var is RefNoteCardCls:
			var note: RefNoteCardCls = note_var
			if is_instance_valid(note):
				note.set_selected(_selected_notes.has(nk_var))
	for gk_var: Variant in _groups_by_key.keys():
		var grp_var: Variant = _groups_by_key.get(gk_var)
		if grp_var is RefGroupBoxCls:
			var grp: RefGroupBoxCls = grp_var
			if is_instance_valid(grp):
				grp.set_selected(_selected_groups.has(gk_var))
	_update_group_button_state()


## Returns all currently selected card target dictionaries (`{ch_id, card_id}`).
func _collect_selected_card_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key_var: Variant in _selected_cards.keys():
		var info_var: Variant = _selected_cards.get(key_var)
		if info_var is Dictionary:
			out.append(info_var)
	return out


## Returns all currently selected sticky note target dictionaries (`{ch_id, note_id}`).
func _collect_selected_note_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key_var: Variant in _selected_notes.keys():
		var info_var: Variant = _selected_notes.get(key_var)
		if info_var is Dictionary:
			out.append(info_var)
	return out


## Returns all currently selected group target dictionaries (`{ch_id, group_id}`).
func _collect_selected_group_targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key_var: Variant in _selected_groups.keys():
		var info_var: Variant = _selected_groups.get(key_var)
		if info_var is Dictionary:
			out.append(info_var)
	return out


## Switches active chapter when user chooses a different entry in the toolbar dropdown.
func _on_chapter_selected(idx: int) -> void:
	if _suppress_ui_events or _project.is_empty():
		return
	var meta: Variant = _chapter_opt.get_item_metadata(idx)
	var ch_id: String = str(meta)
	if ch_id.is_empty() or ch_id == str(_project.get("active_chapter_id", "")):
		return
	if not DataStore.active_project_id.is_empty():
		DataStore.set_active_chapter(DataStore.active_project_id, ch_id, "ref_board")
		return
	_flush_pending_card_save()
	_flush_pending_view_save()
	_project["active_chapter_id"] = ch_id
	_rebuild_canvas(true)
	_rebuild_media_list()
	_update_zoom_label()


## Toggles between single-chapter view and side-by-side All-Chapters Mega-Board mode.
func _on_all_chapters_toggled(toggled_on: bool) -> void:
	_all_chapters_mode = toggled_on
	_rebuild_canvas(true)
	_rebuild_media_list()
	_update_zoom_label()


## Fits all visible cards/frames into the canvas viewport.
func _on_fit_pressed() -> void:
	_canvas.fit_all()


## Resets canvas zoom to 100% anchored at viewport center.
func _on_reset_zoom_pressed() -> void:
	_canvas.reset_zoom()


## Schedules debounced persistence of active chapter view offset/zoom on canvas pan/zoom.
func _on_canvas_view_changed(offset: Vector2, zoom: float) -> void:
	_update_zoom_label()
	if _all_chapters_mode or _project.is_empty():
		return
	var ch: Dictionary = ProjectSchemaCls.get_active_chapter(_project)
	if ch.is_empty():
		return
	var rb: Dictionary = _get_ref_board(ch)
	rb["view_offset"] = [offset.x, offset.y]
	rb["zoom"] = zoom
	var pid: String = DataStore.active_project_id
	if pid.is_empty():
		return
	_pending_view_save = true
	_pending_view_project_id = pid
	if _view_save_timer != null and is_inside_tree():
		_view_save_timer.start()
	else:
		_flush_pending_view_save()


## Opens the image file dialog placing imported files at the pending cursor or viewport center.
func _on_images_selected(paths: PackedStringArray) -> void:
	var target_world: Vector2 = (
		_pending_add_world_pos if _has_pending_add_pos
		else _canvas.screen_to_world(_canvas.size * 0.5)
	)
	_has_pending_add_pos = false
	var ch_id: String = _resolve_drop_chapter_id(target_world.x)
	if ch_id.is_empty():
		return
	var list: Array[String] = []
	for p: String in paths:
		list.append(p)
	_add_images_to_chapter(ch_id, list, target_world)


## Opens the image picker targeting the double-clicked canvas world position.
func _on_canvas_add_image_requested(world_pos: Vector2) -> void:
	if _project.is_empty():
		return
	_pending_add_world_pos = world_pos
	_has_pending_add_pos = true
	FocusLifecycleCls.open_modal(
		_image_dialog, _image_dialog.get_line_edit(), _canvas
	)


## Applies marquee rectangle selection (or clears on empty click) across live image cards.
func _on_canvas_marquee_selected(world_rect: Rect2, additive: bool, toggle: bool) -> void:
	if not additive and not toggle:
		_selected_cards.clear()
		_selected_notes.clear()
		_selected_groups.clear()
		_focused_card_ch_id = ""
		_focused_card_id = ""
		_focused_group_ch_id = ""
		_focused_group_id = ""
	if world_rect.size == Vector2.ZERO:
		_sync_selection_visuals()
		return
	for ck_var: Variant in _cards_by_key.keys():
		var card_var: Variant = _cards_by_key.get(ck_var)
		if not (card_var is RefImageCardCls):
			continue
		var card: RefImageCardCls = card_var
		if not is_instance_valid(card):
			continue
		if world_rect.intersects(Rect2(card.position, card.size)):
			if toggle and _selected_cards.has(ck_var):
				_selected_cards.erase(ck_var)
			else:
				_selected_cards[ck_var] = {"ch_id": card.chapter_id, "card_id": card.card_id}
				_focused_card_ch_id = card.chapter_id
				_focused_card_id = card.card_id
	for nk_var: Variant in _notes_by_key.keys():
		var note_var: Variant = _notes_by_key.get(nk_var)
		if not (note_var is RefNoteCardCls):
			continue
		var note: RefNoteCardCls = note_var
		if not is_instance_valid(note):
			continue
		if world_rect.intersects(Rect2(note.position, note.size)):
			if toggle and _selected_notes.has(nk_var):
				_selected_notes.erase(nk_var)
			else:
				_selected_notes[nk_var] = {"ch_id": note.chapter_id, "note_id": note.note_id}
	_sync_selection_visuals()


## Populates and displays the right-click context menu at `screen_pos`.
func _on_canvas_context_menu(screen_pos: Vector2, world_pos: Vector2) -> void:
	if _context_menu == null or _project.is_empty():
		return
	_context_world_pos = world_pos
	_context_menu.clear()
	var sel_count: int = _selected_cards.size() + _selected_notes.size()
	var has_groupable: bool = sel_count > 0
	var has_cards: bool = not _selected_cards.is_empty()
	var has_any_sel: bool = (
		has_groupable
		or not _selected_groups.is_empty()
		or not _focused_card_id.is_empty()
		or not _focused_group_id.is_empty()
	)
	_context_menu.add_item(Loc.t("ref_ctx_add_images"), ContextCmd.ADD_IMAGES)
	_context_menu.add_item(Loc.t("ref_ctx_paste"), ContextCmd.PASTE_CLIPBOARD)
	_context_menu.add_separator()
	_context_menu.add_item(Loc.t("ref_ctx_group"), ContextCmd.GROUP_SELECTED)
	_context_menu.set_item_disabled(
		_context_menu.get_item_index(ContextCmd.GROUP_SELECTED), not has_groupable
	)
	_context_menu.add_item(_loc_t("ref_ctx_align_row", "Align Row"), ContextCmd.ALIGN_ROW)
	_context_menu.set_item_disabled(
		_context_menu.get_item_index(ContextCmd.ALIGN_ROW), sel_count < 2
	)
	_context_menu.add_item(_loc_t("ref_ctx_tidy_grid", "Tidy Grid"), ContextCmd.TIDY_GRID)
	_context_menu.set_item_disabled(
		_context_menu.get_item_index(ContextCmd.TIDY_GRID), sel_count < 2
	)
	_context_menu.add_item(Loc.t("ref_ctx_duplicate"), ContextCmd.DUPLICATE_SELECTED)
	_context_menu.set_item_disabled(
		_context_menu.get_item_index(ContextCmd.DUPLICATE_SELECTED),
		not (has_cards or not _focused_card_id.is_empty())
	)
	_context_menu.add_item(Loc.t("ref_ctx_delete"), ContextCmd.DELETE_SELECTED)
	_context_menu.set_item_disabled(
		_context_menu.get_item_index(ContextCmd.DELETE_SELECTED), not has_any_sel
	)
	_context_menu.add_separator()
	_context_menu.add_item(Loc.t("ref_ctx_fit_all"), ContextCmd.FIT_ALL)
	var clamped_screen: Vector2 = Vector2(
		clampf(screen_pos.x, 0.0, maxf(0.0, _canvas.size.x)),
		clampf(screen_pos.y, 0.0, maxf(0.0, _canvas.size.y))
	)
	var vp_pt: Vector2 = _canvas.get_global_transform() * clamped_screen
	var win: Window = get_window()
	var popup_pt: Vector2i = Vector2i(vp_pt)
	if win != null and not win.is_embedding_subwindows():
		popup_pt += win.position
	_context_menu.position = popup_pt
	_context_menu.reset_size()
	_context_menu.popup()


## Opens the canvas context menu anchored to a keyboard-focused [RefImageCard].
func _on_card_context_menu_requested(
	card_id: String, world_pos: Vector2, ch_id: String
) -> void:
	_focused_group_ch_id = ""
	_focused_group_id = ""
	_focused_card_ch_id = ch_id
	_focused_card_id = card_id
	var screen_pos: Vector2 = _canvas.world_to_screen(world_pos)
	_on_canvas_context_menu(screen_pos, world_pos)


## Opens the canvas context menu anchored to a keyboard-focused [RefGroupBox].
func _on_group_context_menu_requested(
	group_id: String, world_pos: Vector2, ch_id: String
) -> void:
	_focused_card_ch_id = ""
	_focused_card_id = ""
	_focused_group_ch_id = ch_id
	_focused_group_id = group_id
	var screen_pos: Vector2 = _canvas.world_to_screen(world_pos)
	_on_canvas_context_menu(screen_pos, world_pos)


## Executes the selected right-click context menu action.
func _on_context_menu_id_pressed(cmd_id: int) -> void:
	match cmd_id:
		ContextCmd.ADD_IMAGES:
			_on_canvas_add_image_requested(_context_world_pos)
		ContextCmd.PASTE_CLIPBOARD:
			_paste_from_clipboard(_context_world_pos)
		ContextCmd.GROUP_SELECTED:
			_group_selected_cards()
		ContextCmd.ALIGN_ROW:
			_arrange_selected_items(false)
		ContextCmd.TIDY_GRID:
			_arrange_selected_items(true)
		ContextCmd.DUPLICATE_SELECTED:
			_duplicate_selected_cards()
		ContextCmd.DELETE_SELECTED:
			_delete_selected_items()
		ContextCmd.FIT_ALL:
			_canvas.fit_all()


## Handles video/audio files selected from the `+ Add Media` dialog.
func _on_media_selected(paths: PackedStringArray) -> void:
	var ch_id: String = str(ProjectSchemaCls.get_active_chapter(_project).get("id", ""))
	if ch_id.is_empty():
		return
	var list: Array[String] = []
	for p: String in paths:
		list.append(p)
	_add_media_to_chapter(ch_id, list)


## Routes OS drag-dropped files into canvas images or sidebar video/audio refs.
func _on_files_dropped(files: PackedStringArray) -> void:
	if not is_visible_in_tree() or DataStore.active_project_id.is_empty() or _project.is_empty():
		return
	var img_paths: Array[String] = []
	var media_paths: Array[String] = []
	for raw: String in files:
		var ext: String = raw.get_extension().to_lower()
		if IMAGE_EXTS.has(ext):
			img_paths.append(raw)
		elif VIDEO_EXTS.has(ext) or AUDIO_EXTS.has(ext):
			media_paths.append(raw)
	var local_drop: Vector2 = _canvas.get_local_mouse_position()
	var world_drop: Vector2 = _canvas.screen_to_world(local_drop)
	var target_ch: String = _resolve_drop_chapter_id(world_drop.x)
	if not img_paths.is_empty():
		_add_images_to_chapter(target_ch, img_paths, world_drop)
	if not media_paths.is_empty():
		_add_media_to_chapter(target_ch, media_paths)


## Syncs relative coordinates and size for a moved/resized card and any selected siblings.
func _sync_card_and_selection_geometry(
	ch_id: String, card_id: String, pos: Vector2, sz: Vector2
) -> void:
	_sync_card_dict_geometry(ch_id, card_id, pos, sz)
	var dragged_key: String = _make_sel_key(ch_id, card_id)
	if _selected_cards.size() > 1 and _selected_cards.has(dragged_key):
		for sel_key_var: Variant in _selected_cards.keys():
			if str(sel_key_var) == dragged_key:
				continue
			var other_var: Variant = _cards_by_key.get(sel_key_var)
			if other_var is RefImageCardCls:
				var other: RefImageCardCls = other_var
				if is_instance_valid(other):
					_sync_card_dict_geometry(
						other.chapter_id, other.card_id, other.position, other.size
					)


## Saves updated relative card coordinates and size once after a drag/resize gesture ends.
func _on_card_changed(ch_id: String, card_id: String, pos: Vector2, sz: Vector2) -> void:
	_sync_card_and_selection_geometry(ch_id, card_id, pos, sz)
	_save_project("Ref Board: Move Card")


## Syncs nudged/resized card geometry immediately and debounces project persistence.
func _on_card_nudged(ch_id: String, card_id: String, pos: Vector2, sz: Vector2) -> void:
	_sync_card_and_selection_geometry(ch_id, card_id, pos, sz)
	_schedule_debounced_board_save("Ref Board: Move Card")


## Writes world position and size back to the matching chapter image dictionary.
func _sync_card_dict_geometry(ch_id: String, card_id: String, pos: Vector2, sz: Vector2) -> void:
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return
	var rb: Dictionary = _get_ref_board(ch)
	var imgs_var: Variant = rb.get("images")
	if not (imgs_var is Array):
		return
	var imgs: Array = imgs_var
	var rel_pos: Vector2 = pos - (_get_mega_offset(ch_id) if _all_chapters_mode else Vector2.ZERO)
	for item_var: Variant in imgs:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		if str(d.get("id", "")) == card_id:
			d["x"] = rel_pos.x
			d["y"] = rel_pos.y
			d["w"] = sz.x
			d["h"] = sz.y
			return


## Updates multi-selection state when a [RefImageCard] receives a left-mouse press.
func _on_card_clicked(card_id: String, shift_held: bool, ctrl_held: bool, ch_id: String) -> void:
	var key: String = _make_sel_key(ch_id, card_id)
	if ctrl_held:
		if _selected_cards.has(key):
			_selected_cards.erase(key)
		else:
			_selected_cards[key] = {"ch_id": ch_id, "card_id": card_id}
	elif shift_held:
		_selected_cards[key] = {"ch_id": ch_id, "card_id": card_id}
	elif not _selected_cards.has(key):
		_selected_cards.clear()
		_selected_notes.clear()
		_selected_groups.clear()
		_selected_cards[key] = {"ch_id": ch_id, "card_id": card_id}
	_focused_card_ch_id = ch_id if _selected_cards.has(key) else ""
	_focused_card_id = card_id if _selected_cards.has(key) else ""
	_sync_selection_visuals()


## Translates all other selected cards in unison while one selected card is dragged.
func _on_card_drag_delta(card_id: String, world_delta: Vector2, ch_id: String) -> void:
	var dragged_key: String = _make_sel_key(ch_id, card_id)
	if not _selected_cards.has(dragged_key):
		return
	for sel_key_var: Variant in _selected_cards.keys():
		if str(sel_key_var) == dragged_key:
			continue
		var other_var: Variant = _cards_by_key.get(sel_key_var)
		if other_var is RefImageCardCls:
			var other: RefImageCardCls = other_var
			if is_instance_valid(other):
				other.position += world_delta


## Updates selection when a [RefGroupBox] header or resize handle is clicked.
func _on_group_selected(group_id: String, shift_held: bool, ctrl_held: bool, ch_id: String) -> void:
	var key: String = _make_sel_key(ch_id, group_id)
	if ctrl_held:
		if _selected_groups.has(key):
			_selected_groups.erase(key)
		else:
			_selected_groups[key] = {"ch_id": ch_id, "group_id": group_id}
	elif shift_held:
		_selected_groups[key] = {"ch_id": ch_id, "group_id": group_id}
	elif not _selected_groups.has(key):
		_selected_cards.clear()
		_selected_notes.clear()
		_selected_groups.clear()
		_selected_groups[key] = {"ch_id": ch_id, "group_id": group_id}
	_focused_card_ch_id = ""
	_focused_card_id = ""
	_focused_group_ch_id = ch_id if _selected_groups.has(key) else ""
	_focused_group_id = group_id if _selected_groups.has(key) else ""
	_sync_selection_visuals()


## Records the most recently focused [RefGroupBox] for keyboard actions.
func _on_group_focused(group_id: String, ch_id: String) -> void:
	_focused_card_ch_id = ""
	_focused_card_id = ""
	_focused_group_ch_id = ch_id
	_focused_group_id = group_id


## Moves all explicit member and contained cards in unison during a [RefGroupBox] header drag.
func _on_group_moved(group_id: String, world_delta: Vector2, ch_id: String) -> void:
	var gkey: String = _make_sel_key(ch_id, group_id)
	var grp_var: Variant = _groups_by_key.get(gkey)
	if not (grp_var is RefGroupBoxCls):
		return
	var grp: RefGroupBoxCls = grp_var
	if _active_drag_group_key != gkey:
		_active_drag_group_key = gkey
		_active_drag_group_card_keys.clear()
		var seen: Dictionary = {}
		var old_rect: Rect2 = Rect2(grp.position - world_delta, grp.size)
		for mid: String in grp.member_ids:
			var mk: String = _make_sel_key(ch_id, mid)
			if _cards_by_key.has(mk) and not seen.has(mk):
				seen[mk] = true
				_active_drag_group_card_keys.append(mk)
		for ck_var: Variant in _cards_by_key.keys():
			var ck: String = str(ck_var)
			if seen.has(ck):
				continue
			var card_var: Variant = _cards_by_key.get(ck_var)
			if card_var is RefImageCardCls:
				var card: RefImageCardCls = card_var
				if card.chapter_id == ch_id and old_rect.has_point(card.position + card.size * 0.5):
					seen[ck] = true
					_active_drag_group_card_keys.append(ck)
	for ck: String in _active_drag_group_card_keys:
		var card_var: Variant = _cards_by_key.get(ck)
		if card_var is RefImageCardCls:
			var card: RefImageCardCls = card_var
			if is_instance_valid(card):
				card.position += world_delta


## Syncs a [RefGroupBox] dictionary and any member/contained cards dragged with it.
func _sync_group_and_dragged_cards(
	group_id: String, ch_id: String, clear_drag_state: bool
) -> bool:
	var gkey: String = _make_sel_key(ch_id, group_id)
	var grp_var: Variant = _groups_by_key.get(gkey)
	if not (grp_var is RefGroupBoxCls):
		return false
	var grp: RefGroupBoxCls = grp_var
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return false
	var origin: Vector2 = _get_mega_offset(ch_id) if _all_chapters_mode else Vector2.ZERO
	var serialized: Dictionary = grp.to_data(origin)
	var rb: Dictionary = _get_ref_board(ch)
	var groups_var: Variant = rb.get("groups")
	if groups_var is Array:
		var groups: Array = groups_var
		for i: int in range(groups.size()):
			var item_var: Variant = groups[i]
			if item_var is Dictionary and str((item_var as Dictionary).get("id", "")) == group_id:
				groups[i] = serialized
				break
	if _active_drag_group_key == gkey:
		for ck: String in _active_drag_group_card_keys:
			var card_var: Variant = _cards_by_key.get(ck)
			if card_var is RefImageCardCls:
				var card: RefImageCardCls = card_var
				if is_instance_valid(card):
					_sync_card_dict_geometry(
						card.chapter_id, card.card_id, card.position, card.size
					)
		if clear_drag_state:
			_active_drag_group_key = ""
			_active_drag_group_card_keys.clear()
	return true


## Persists edited [RefGroupBox] metadata/geometry and any cards dragged with it.
func _on_group_changed(group_id: String, _data: Dictionary, ch_id: String) -> void:
	if _sync_group_and_dragged_cards(group_id, ch_id, true):
		_save_project("Ref Board: Update Group")


## Syncs keyboard-nudged/resized [RefGroupBox] geometry immediately and debounces persistence.
func _on_group_nudged(group_id: String, _data: Dictionary, ch_id: String) -> void:
	if not _sync_group_and_dragged_cards(group_id, ch_id, false):
		return
	_schedule_debounced_board_save("Ref Board: Update Group")


## Deletes a [RefGroupBox] only, preserving all cards inside it, and restores focus.
func _on_group_deleted(group_id: String, ch_id: String) -> void:
	var deleting_keys: Dictionary = {_make_sel_key(ch_id, group_id): true}
	var restore_target: Control = (
		_pick_group_delete_focus_target(deleting_keys, {})
		if _is_focus_within_group_keys(deleting_keys)
		else null
	)
	if _remove_group_data_and_node(ch_id, group_id):
		_save_project("Ref Board: Delete Group")
		if restore_target != null:
			FocusLifecycleCls.focus_control(restore_target)


## Returns true if current keyboard focus or tracked focused group is among `deleting_keys`.
func _is_focus_within_group_keys(deleting_keys: Dictionary) -> bool:
	var vp: Viewport = get_viewport()
	var owner: Control = vp.gui_get_focus_owner() if vp != null else null
	if owner != null and is_instance_valid(owner):
		for key_var: Variant in deleting_keys.keys():
			var grp_var: Variant = _groups_by_key.get(key_var)
			if grp_var is RefGroupBoxCls:
				var grp: RefGroupBoxCls = grp_var
				if is_instance_valid(grp) and (owner == grp or grp.is_ancestor_of(owner)):
					return true
	var focused_key: String = _make_sel_key(_focused_group_ch_id, _focused_group_id)
	return not _focused_group_id.is_empty() and deleting_keys.has(focused_key)


## Picks an adjacent remaining [RefGroupBox], remaining [RefImageCard], or `_canvas` after delete.
func _pick_group_delete_focus_target(
	deleting_group_keys: Dictionary, deleting_card_keys: Dictionary
) -> Control:
	var world: Control = _canvas.get_world_node()
	var groups: Array[RefGroupBoxCls] = []
	var cards: Array[RefImageCardCls] = []
	for child: Node in world.get_children():
		if child is RefGroupBoxCls:
			var grp: RefGroupBoxCls = child
			if is_instance_valid(grp) and not grp.is_queued_for_deletion():
				groups.append(grp)
		elif child is RefImageCardCls:
			var card: RefImageCardCls = child
			if is_instance_valid(card) and not card.is_queued_for_deletion():
				cards.append(card)
	var vp: Viewport = get_viewport()
	var owner: Control = vp.gui_get_focus_owner() if vp != null else null
	var focused_key: String = _make_sel_key(_focused_group_ch_id, _focused_group_id)
	var anchor_idx: int = _find_group_focus_anchor(groups, owner, focused_key, deleting_group_keys)
	var next_grp: Control = _pick_remaining_group(groups, anchor_idx, deleting_group_keys)
	if next_grp != null:
		return next_grp
	for c: RefImageCardCls in cards:
		var ck: String = _make_sel_key(c.chapter_id, c.card_id)
		if not deleting_card_keys.has(ck):
			return c
	return _canvas


## Resolves the anchor index in `groups` corresponding to the focused or deleted group.
func _find_group_focus_anchor(
	groups: Array[RefGroupBoxCls],
	owner: Control,
	focused_key: String,
	deleting_group_keys: Dictionary
) -> int:
	var anchor_idx: int = -1
	for i: int in range(groups.size()):
		var g: RefGroupBoxCls = groups[i]
		if owner != null and is_instance_valid(owner) and (owner == g or g.is_ancestor_of(owner)):
			return i
		if anchor_idx < 0 and not _focused_group_id.is_empty():
			if _make_sel_key(g.chapter_id, g.group_id) == focused_key:
				anchor_idx = i
	if anchor_idx >= 0:
		return anchor_idx
	for i: int in range(groups.size()):
		var gk: String = _make_sel_key(groups[i].chapter_id, groups[i].group_id)
		if deleting_group_keys.has(gk):
			return i
	return -1


## Picks the nearest surviving [RefGroupBox] after or before `anchor_idx`, or `null`.
func _pick_remaining_group(
	groups: Array[RefGroupBoxCls], anchor_idx: int, deleting_group_keys: Dictionary
) -> Control:
	if anchor_idx >= 0:
		for i: int in range(anchor_idx + 1, groups.size()):
			var gk_next: String = _make_sel_key(groups[i].chapter_id, groups[i].group_id)
			if not deleting_group_keys.has(gk_next):
				return groups[i]
		for i: int in range(anchor_idx - 1, -1, -1):
			var gk_prev: String = _make_sel_key(groups[i].chapter_id, groups[i].group_id)
			if not deleting_group_keys.has(gk_prev):
				return groups[i]
	else:
		for g: RefGroupBoxCls in groups:
			var gk_any: String = _make_sel_key(g.chapter_id, g.group_id)
			if not deleting_group_keys.has(gk_any):
				return g
	return null


## Removes a group box dictionary and its live node without deleting any cards.
func _remove_group_data_and_node(ch_id: String, group_id: String) -> bool:
	if _focused_group_ch_id == ch_id and _focused_group_id == group_id:
		_focused_group_ch_id = ""
		_focused_group_id = ""
	var gkey: String = _make_sel_key(ch_id, group_id)
	if _active_drag_group_key == gkey:
		_active_drag_group_key = ""
		_active_drag_group_card_keys.clear()
	_selected_groups.erase(gkey)
	var removed_data: bool = false
	var ch: Dictionary = _find_chapter(ch_id)
	if not ch.is_empty():
		var rb: Dictionary = _get_ref_board(ch)
		var groups_var: Variant = rb.get("groups")
		if groups_var is Array:
			var groups: Array = groups_var
			for i: int in range(groups.size() - 1, -1, -1):
				var item_var: Variant = groups[i]
				if item_var is Dictionary:
					var item_d: Dictionary = item_var
					if str(item_d.get("id", "")) == group_id:
						groups.remove_at(i)
						removed_data = true
						break
	var grp_var: Variant = _groups_by_key.get(gkey)
	_groups_by_key.erase(gkey)
	if grp_var is RefGroupBoxCls:
		var grp: RefGroupBoxCls = grp_var
		if is_instance_valid(grp):
			var world: Control = _canvas.get_world_node()
			if grp.get_parent() == world:
				world.remove_child(grp)
			grp.queue_free()
	_empty_hint.visible = (_cards_by_key.is_empty() and _groups_by_key.is_empty())
	return removed_data


## Records the most recently focused reference image card for keyboard actions.
func _on_card_focused(card_id: String, ch_id: String) -> void:
	_focused_group_ch_id = ""
	_focused_group_id = ""
	_focused_card_ch_id = ch_id
	_focused_card_id = card_id


## Deletes a reference image card from its owning chapter, saves, and restores focus.
func _on_card_deleted(ch_id: String, card_id: String) -> void:
	var deleting_keys: Dictionary = {_make_sel_key(ch_id, card_id): true}
	var restore_target: Control = (
		_pick_card_delete_focus_target(deleting_keys)
		if _is_focus_within_card_keys(deleting_keys)
		else null
	)
	if _remove_card_data_and_node(ch_id, card_id):
		_save_project("Ref Board: Delete Card")
		if restore_target != null:
			FocusLifecycleCls.focus_control(restore_target)


## Returns true if current keyboard focus or tracked focused card is among `deleting_keys`.
func _is_focus_within_card_keys(deleting_keys: Dictionary) -> bool:
	var vp: Viewport = get_viewport()
	var owner: Control = vp.gui_get_focus_owner() if vp != null else null
	if owner != null and is_instance_valid(owner):
		for key_var: Variant in deleting_keys.keys():
			var card_var: Variant = _cards_by_key.get(key_var)
			if card_var is RefImageCardCls:
				var card: RefImageCardCls = card_var
				if is_instance_valid(card) and (owner == card or card.is_ancestor_of(owner)):
					return true
	var focused_key: String = _make_sel_key(_focused_card_ch_id, _focused_card_id)
	return not _focused_card_id.is_empty() and deleting_keys.has(focused_key)


## Picks an adjacent remaining [RefImageCard] or `_canvas` to receive focus after card deletion.
func _pick_card_delete_focus_target(deleting_keys: Dictionary) -> Control:
	var world: Control = _canvas.get_world_node()
	var cards: Array[RefImageCardCls] = []
	for child: Node in world.get_children():
		if child is RefImageCardCls:
			var card: RefImageCardCls = child
			if is_instance_valid(card) and not card.is_queued_for_deletion():
				cards.append(card)
	var vp: Viewport = get_viewport()
	var owner: Control = vp.gui_get_focus_owner() if vp != null else null
	var focused_key: String = _make_sel_key(_focused_card_ch_id, _focused_card_id)
	var anchor_idx: int = -1
	for i: int in range(cards.size()):
		var c: RefImageCardCls = cards[i]
		if owner != null and is_instance_valid(owner) and (owner == c or c.is_ancestor_of(owner)):
			anchor_idx = i
			break
		if anchor_idx < 0 and not _focused_card_id.is_empty():
			if _make_sel_key(c.chapter_id, c.card_id) == focused_key:
				anchor_idx = i
	if anchor_idx < 0:
		for i: int in range(cards.size()):
			var ck: String = _make_sel_key(cards[i].chapter_id, cards[i].card_id)
			if deleting_keys.has(ck):
				anchor_idx = i
				break
	if anchor_idx >= 0:
		for i: int in range(anchor_idx + 1, cards.size()):
			var ck_next: String = _make_sel_key(cards[i].chapter_id, cards[i].card_id)
			if not deleting_keys.has(ck_next):
				return cards[i]
		for i: int in range(anchor_idx - 1, -1, -1):
			var ck_prev: String = _make_sel_key(cards[i].chapter_id, cards[i].card_id)
			if not deleting_keys.has(ck_prev):
				return cards[i]
	else:
		for c: RefImageCardCls in cards:
			var ck_any: String = _make_sel_key(c.chapter_id, c.card_id)
			if not deleting_keys.has(ck_any):
				return c
	return _canvas


## Removes a card dictionary, strips it from group member lists, and frees its node.
func _remove_card_data_and_node(ch_id: String, card_id: String) -> bool:
	if _focused_card_ch_id == ch_id and _focused_card_id == card_id:
		_focused_card_ch_id = ""
		_focused_card_id = ""
	var ckey: String = _make_sel_key(ch_id, card_id)
	_selected_cards.erase(ckey)
	_cards_by_key.erase(ckey)
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return false
	var rb: Dictionary = _get_ref_board(ch)
	var removed: bool = false
	var imgs_var: Variant = rb.get("images")
	if imgs_var is Array:
		var imgs: Array = imgs_var
		for i: int in range(imgs.size() - 1, -1, -1):
			var item_var: Variant = imgs[i]
			if item_var is Dictionary:
				var item_d: Dictionary = item_var
				if str(item_d.get("id", "")) == card_id:
					imgs.remove_at(i)
					removed = true
					break
	if removed:
		_strip_card_from_groups(rb, ch_id, card_id)
		_remove_card_node(ch_id, card_id)
	return removed


## Removes a deleted card ID from persisted group dictionaries and live [RefGroupBox] nodes.
func _strip_card_from_groups(rb: Dictionary, ch_id: String, card_id: String) -> void:
	var groups_var: Variant = rb.get("groups")
	if groups_var is Array:
		var groups: Array = groups_var
		for g_var: Variant in groups:
			if g_var is Dictionary:
				var g_d: Dictionary = g_var
				var m_var: Variant = g_d.get("member_ids")
				if m_var is Array:
					(m_var as Array).erase(card_id)
	for gk_var: Variant in _groups_by_key.keys():
		var grp_var: Variant = _groups_by_key.get(gk_var)
		if grp_var is RefGroupBoxCls:
			var grp: RefGroupBoxCls = grp_var
			if grp.chapter_id == ch_id:
				grp.member_ids.erase(card_id)


## Removes one matching [RefImageCard] node from the world and updates empty hint visibility.
func _remove_card_node(ch_id: String, card_id: String) -> void:
	var world: Control = _canvas.get_world_node()
	var remaining: int = 0
	for child: Node in world.get_children():
		if child is RefImageCardCls:
			var card: RefImageCardCls = child
			if card.chapter_id == ch_id and card.card_id == card_id:
				world.remove_child(card)
				card.queue_free()
			else:
				remaining += 1
		elif child is RefGroupBoxCls:
			remaining += 1
	_empty_hint.visible = (remaining == 0)


## Commits an edited note string on a media reference row when changed.
func _on_media_note_committed(ch_id: String, media_id: String, new_note: String) -> void:
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return
	var rb: Dictionary = _get_ref_board(ch)
	var refs_var: Variant = rb.get("media_refs")
	if not (refs_var is Array):
		return
	var refs: Array = refs_var
	for item_var: Variant in refs:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		if str(d.get("id", "")) == media_id:
			if str(d.get("note", "")) != new_note:
				d["note"] = new_note
				_save_project("Ref Board: Edit Media Note")
			return


## Removes a video/audio reference from its owning chapter and refreshes the sidebar.
func _on_media_deleted(ch_id: String, media_id: String) -> void:
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return
	var rb: Dictionary = _get_ref_board(ch)
	var refs_var: Variant = rb.get("media_refs")
	if not (refs_var is Array):
		return
	var refs: Array = refs_var
	for i: int in range(refs.size() - 1, -1, -1):
		var item_var: Variant = refs[i]
		if item_var is Dictionary:
			var item_d: Dictionary = item_var
			if str(item_d.get("id", "")) == media_id:
				refs.remove_at(i)
				_save_project("Ref Board: Delete Media")
				_rebuild_media_list()
				return


## Flushes deferred project, structure, chapter, and locale updates once in precedence order.
func _flush_deferred_state() -> void:
	var need_project: bool = _project_dirty
	var need_structure: bool = _structure_dirty
	var need_chapter: bool = _chapter_dirty
	var pending_ch: String = _pending_chapter_id
	var need_locale: bool = _locale_dirty
	if not (need_project or need_structure or need_chapter or need_locale):
		return
	_project_dirty = false
	_structure_dirty = false
	_chapter_dirty = false
	_pending_chapter_id = ""
	_locale_dirty = false

	var did_refresh: bool = false
	if need_project or need_structure:
		if need_locale:
			_apply_locale(false)
		var pid: String = DataStore.active_project_id
		_project = DataStore.load_project(pid) if not pid.is_empty() else {}
		if (
			need_chapter
			and not pending_ch.is_empty()
			and not _project.is_empty()
			and ProjectSchemaCls.find_chapter_index(_project, pending_ch) >= 0
		):
			_project["active_chapter_id"] = pending_ch
		_refresh_all(need_project)
		did_refresh = true
	elif need_chapter and not _project.is_empty() and not pending_ch.is_empty():
		if str(_project.get("active_chapter_id", "")) != pending_ch:
			if need_locale:
				_apply_locale(false)
			_project["active_chapter_id"] = pending_ch
			_refresh_all(not _all_chapters_mode)
			did_refresh = true

	if need_locale and not did_refresh:
		_apply_locale(true)


## Reloads project data when a different project is opened, deferring rebuild while hidden.
func _on_project_opened(project_id: String) -> void:
	_flush_pending_card_save()
	_flush_pending_view_save()
	_structure_dirty = false
	_chapter_dirty = false
	_pending_chapter_id = ""
	if not is_visible_in_tree():
		_project_dirty = true
		return
	_project_dirty = false
	_project = DataStore.load_project(project_id) if not project_id.is_empty() else {}
	_refresh_all(true)


## Reloads project data when another tab or history undo/redo modifies structure.
func _on_project_structure_changed(project_id: String, source_tab: String) -> void:
	if source_tab == "ref_board" or project_id != DataStore.active_project_id:
		return
	if source_tab == "history":
		_cancel_pending_card_save()
		_pending_view_save = false
		_pending_view_project_id = ""
		if _view_save_timer != null:
			_view_save_timer.stop()
	else:
		_flush_pending_card_save()
		_flush_pending_view_save()
	if not is_visible_in_tree():
		_structure_dirty = true
		return
	_structure_dirty = false
	_project = DataStore.load_project(project_id)
	_refresh_all(false)


## Syncs active chapter selection and board display when another tab switches chapter.
func _on_active_chapter_changed(project_id: String, chapter_id: String) -> void:
	if project_id != DataStore.active_project_id:
		return
	if not is_visible_in_tree():
		_chapter_dirty = true
		_pending_chapter_id = chapter_id
		return
	if _project.is_empty():
		return
	if str(_project.get("active_chapter_id", "")) == chapter_id:
		return
	_project["active_chapter_id"] = chapter_id
	_refresh_all(not _all_chapters_mode)


## Re-applies EN/RU localization strings when language toggles, deferring while hidden.
func _on_language_changed(_lang_code: String) -> void:
	if not is_visible_in_tree():
		_locale_dirty = true
		return
	_locale_dirty = false
	_apply_locale(true)


## Looks up a localization key via Loc autoload with a local literal fallback.
static func _loc_t(key: String, fallback: String) -> String:
	var val: String = Loc.t(key)
	if val.is_empty() or val == key:
		return fallback
	return val


## Auto-detects a compact web link kind slug from `raw_url`.
static func detect_link_kind(raw_url: String) -> String:
	var lower: String = raw_url.strip_edges().to_lower()
	if lower.contains("docs.google.com/spreadsheets"):
		return "sheets"
	if lower.contains("docs.google.com/document"):
		return "docs"
	if lower.contains("youtube.com") or lower.contains("youtu.be"):
		return "youtube"
	if lower.contains("github.com"):
		return "github"
	if lower.contains("miro.com"):
		return "miro"
	return "web"


## Returns display label and badge color for a detected link kind slug.
static func _link_badge_info(kind: String) -> Dictionary:
	match kind.to_lower():
		"sheets":
			return {"label": _loc_t("ref_badge_sheets", "Sheets"), "color": BADGE_SHEETS_BG}
		"docs":
			return {"label": _loc_t("ref_badge_docs", "Docs"), "color": BADGE_DOCS_BG}
		"youtube":
			return {"label": _loc_t("ref_badge_youtube", "YouTube"), "color": BADGE_YT_BG}
		"github":
			return {"label": _loc_t("ref_badge_github", "GitHub"), "color": BADGE_GH_BG}
		"miro":
			return {"label": _loc_t("ref_badge_miro", "Miro"), "color": BADGE_MIRO_BG}
		_:
			return {"label": _loc_t("ref_badge_web", "Web"), "color": BADGE_WEB_BG}


## Computes horizontal row positions for `rects` separated by `spacing` pixels.
static func compute_align_row_positions(
	rects: Array[Rect2], spacing: float = ARRANGE_SPACING
) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if rects.is_empty():
		return out
	var min_x: float = rects[0].position.x
	var min_y: float = rects[0].position.y
	for r: Rect2 in rects:
		min_x = minf(min_x, r.position.x)
		min_y = minf(min_y, r.position.y)
	var cur_x: float = min_x
	for r: Rect2 in rects:
		out.append(Vector2(cur_x, min_y))
		cur_x += r.size.x + spacing
	return out


## Computes tidy grid positions for `rects` using `ceil(sqrt(N))` columns and `spacing` px gaps.
static func compute_tidy_grid_positions(
	rects: Array[Rect2], spacing: float = ARRANGE_SPACING
) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var count: int = rects.size()
	if count == 0:
		return out
	var min_x: float = rects[0].position.x
	var min_y: float = rects[0].position.y
	for r: Rect2 in rects:
		min_x = minf(min_x, r.position.x)
		min_y = minf(min_y, r.position.y)
	var cols: int = maxi(1, int(ceil(sqrt(float(count)))))
	var row_y: float = min_y
	var idx: int = 0
	while idx < count:
		var cur_x: float = min_x
		var row_max_h: float = 0.0
		var col: int = 0
		while col < cols and idx < count:
			var r: Rect2 = rects[idx]
			out.append(Vector2(cur_x, row_y))
			cur_x += r.size.x + spacing
			row_max_h = maxf(row_max_h, r.size.y)
			col += 1
			idx += 1
		row_y += row_max_h + spacing
	return out


## Arranges >= 2 selected cards and notes into a row or tidy grid with 16px spacing.
func _arrange_selected_items(as_grid: bool) -> bool:
	var items: Array[Control] = []
	for ck_var: Variant in _selected_cards.keys():
		var card_var: Variant = _cards_by_key.get(ck_var)
		if card_var is RefImageCardCls and is_instance_valid(card_var):
			items.append(card_var as Control)
	for nk_var: Variant in _selected_notes.keys():
		var note_var: Variant = _notes_by_key.get(nk_var)
		if note_var is RefNoteCardCls and is_instance_valid(note_var):
			items.append(note_var as Control)
	if items.size() < 2:
		return false
	items.sort_custom(func(a: Control, b: Control) -> bool:
		if absf(a.position.y - b.position.y) > 24.0:
			return a.position.y < b.position.y
		return a.position.x < b.position.x
	)
	var rects: Array[Rect2] = []
	for ctrl: Control in items:
		rects.append(Rect2(ctrl.position, ctrl.size))
	var positions: Array[Vector2] = (
		compute_tidy_grid_positions(rects, ARRANGE_SPACING)
		if as_grid
		else compute_align_row_positions(rects, ARRANGE_SPACING)
	)
	for i: int in range(items.size()):
		var ctrl: Control = items[i]
		ctrl.position = positions[i]
		if ctrl is RefImageCardCls:
			var card: RefImageCardCls = ctrl
			_sync_card_dict_geometry(card.chapter_id, card.card_id, card.position, card.size)
		elif ctrl is RefNoteCardCls:
			var note: RefNoteCardCls = ctrl
			_sync_note_dict_data(note.chapter_id, note.note_id, note.to_data(
				_get_mega_offset(note.chapter_id) if _all_chapters_mode else Vector2.ZERO
			))
	_save_project("Ref Board: Tidy Grid" if as_grid else "Ref Board: Align Row")
	return true


## Spawns [RefNoteCard] nodes for every sticky note in `ch`'s ref board.
func _spawn_chapter_notes(ch: Dictionary, origin: Vector2) -> int:
	var rb: Dictionary = _get_ref_board(ch)
	var notes_var: Variant = rb.get("notes")
	if not (notes_var is Array):
		return 0
	var ch_id: String = str(ch.get("id", ""))
	var notes: Array = notes_var
	var count: int = 0
	for item_var: Variant in notes:
		if not (item_var is Dictionary):
			continue
		var d: Dictionary = item_var
		if str(d.get("id", "")).strip_edges().is_empty():
			continue
		_spawn_single_note(ch_id, d, origin)
		count += 1
	return count


## Instantiates one [RefNoteCard] and connects its edit/drag/menu/delete signals.
func _spawn_single_note(ch_id: String, d: Dictionary, origin: Vector2) -> RefNoteCardCls:
	var note: RefNoteCardCls = RefNoteCardCls.new()
	note.setup(ch_id, d, origin, Callable(_canvas, &"get_zoom"))
	note.note_changed.connect(_on_note_changed)
	note.note_deleted.connect(_on_note_deleted)
	note.note_clicked.connect(_on_note_clicked.bind(ch_id))
	note.note_drag_delta.connect(_on_note_drag_delta.bind(ch_id))
	note.note_context_menu_requested.connect(_on_note_context_menu_requested.bind(ch_id))
	_canvas.get_world_node().add_child(note)
	_notes_by_key[_make_sel_key(ch_id, note.note_id)] = note
	return note


## Creates and persists a new sticky note at viewport center.
func _on_add_note_pressed() -> void:
	if _project.is_empty():
		return
	var world_pos: Vector2 = _canvas.screen_to_world(_canvas.size * 0.5)
	var ch_id: String = _resolve_drop_chapter_id(world_pos.x)
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return
	var origin: Vector2 = _get_mega_offset(ch_id) if _all_chapters_mode else Vector2.ZERO
	var rel: Vector2 = world_pos - origin
	var note_data: Dictionary = {
		"id": _next_uid("note"),
		"title": _loc_t("ref_note_default_title", "Note"),
		"body": "",
		"x": rel.x - 120.0,
		"y": rel.y - 80.0,
		"w": 240.0,
		"h": 160.0,
		"color": RefNoteCardCls.DEFAULT_COLOR_HEX
	}
	var rb: Dictionary = _get_ref_board(ch)
	var notes_var: Variant = rb.get("notes")
	var notes: Array = notes_var if notes_var is Array else []
	rb["notes"] = notes
	notes.append(note_data)
	_spawn_single_note(ch_id, note_data, origin)
	_empty_hint.visible = false
	_save_project("Ref Board: Add Note")


## Writes updated note dictionary fields back into the owning chapter.
func _sync_note_dict_data(ch_id: String, note_id: String, data: Dictionary) -> void:
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return
	var rb: Dictionary = _get_ref_board(ch)
	var notes_var: Variant = rb.get("notes")
	if not (notes_var is Array):
		return
	var notes: Array = notes_var
	for i: int in range(notes.size()):
		var item_var: Variant = notes[i]
		if item_var is Dictionary and str((item_var as Dictionary).get("id", "")) == note_id:
			notes[i] = data
			return


## Saves edited sticky note metadata/geometry and synced sibling positions.
func _on_note_changed(ch_id: String, note_id: String, _data: Dictionary) -> void:
	var nkey: String = _make_sel_key(ch_id, note_id)
	var note_var: Variant = _notes_by_key.get(nkey)
	if note_var is RefNoteCardCls and is_instance_valid(note_var):
		var note: RefNoteCardCls = note_var
		var origin: Vector2 = _get_mega_offset(ch_id) if _all_chapters_mode else Vector2.ZERO
		_sync_note_dict_data(ch_id, note_id, note.to_data(origin))
	_save_project("Ref Board: Update Note")


## Handles sticky note deletion button.
func _on_note_deleted(ch_id: String, note_id: String) -> void:
	if _remove_note_data_and_node(ch_id, note_id):
		_save_project("Ref Board: Delete Note")


## Removes a sticky note dictionary and its live canvas node.
func _remove_note_data_and_node(ch_id: String, note_id: String) -> bool:
	var nkey: String = _make_sel_key(ch_id, note_id)
	_selected_notes.erase(nkey)
	var removed: bool = false
	var ch: Dictionary = _find_chapter(ch_id)
	if not ch.is_empty():
		var rb: Dictionary = _get_ref_board(ch)
		var notes_var: Variant = rb.get("notes")
		if notes_var is Array:
			var notes: Array = notes_var
			for i: int in range(notes.size() - 1, -1, -1):
				var item_var: Variant = notes[i]
				if item_var is Dictionary and str((item_var as Dictionary).get("id", "")) == note_id:
					notes.remove_at(i)
					removed = true
					break
	var note_var: Variant = _notes_by_key.get(nkey)
	_notes_by_key.erase(nkey)
	if note_var is RefNoteCardCls and is_instance_valid(note_var):
		var note: RefNoteCardCls = note_var
		var world: Control = _canvas.get_world_node()
		if note.get_parent() == world:
			world.remove_child(note)
		note.queue_free()
	_empty_hint.visible = (
		_cards_by_key.is_empty() and _notes_by_key.is_empty() and _groups_by_key.is_empty()
	)
	_update_group_button_state()
	return removed


## Updates selection state when a sticky note is clicked.
func _on_note_clicked(note_id: String, shift_held: bool, ctrl_held: bool, ch_id: String) -> void:
	var key: String = _make_sel_key(ch_id, note_id)
	if ctrl_held:
		if _selected_notes.has(key):
			_selected_notes.erase(key)
		else:
			_selected_notes[key] = {"ch_id": ch_id, "note_id": note_id}
	elif shift_held:
		_selected_notes[key] = {"ch_id": ch_id, "note_id": note_id}
	elif not _selected_notes.has(key):
		_selected_cards.clear()
		_selected_notes.clear()
		_selected_groups.clear()
		_selected_notes[key] = {"ch_id": ch_id, "note_id": note_id}
	_sync_selection_visuals()


## Translates selected sibling cards/notes when dragging a selected note.
func _on_note_drag_delta(note_id: String, world_delta: Vector2, ch_id: String) -> void:
	var dragged_key: String = _make_sel_key(ch_id, note_id)
	if not _selected_notes.has(dragged_key):
		return
	for nk_var: Variant in _selected_notes.keys():
		if str(nk_var) == dragged_key:
			continue
		var other_var: Variant = _notes_by_key.get(nk_var)
		if other_var is RefNoteCardCls and is_instance_valid(other_var):
			(other_var as RefNoteCardCls).position += world_delta
	for ck_var: Variant in _selected_cards.keys():
		var card_var: Variant = _cards_by_key.get(ck_var)
		if card_var is RefImageCardCls and is_instance_valid(card_var):
			(card_var as RefImageCardCls).position += world_delta


## Opens canvas context menu anchored to a right-clicked sticky note.
func _on_note_context_menu_requested(
	_note_id: String, world_pos: Vector2, _ch_id: String
) -> void:
	var screen_pos: Vector2 = _canvas.world_to_screen(world_pos)
	_on_canvas_context_menu(screen_pos, world_pos)


## Builds the floating status toast label over the canvas.
func _build_status_toast() -> void:
	_status_toast = Label.new()
	_status_toast.visible = false
	_status_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_toast.add_theme_stylebox_override(
		&"normal",
		ThemeBuilderCls.make_flat_box(
			Color(0.086, 0.102, 0.125, 0.94), ThemeBuilderCls.ACCENT, 5, 10, 6
		)
	)
	_status_toast.add_theme_color_override(&"font_color", Color.WHITE)
	_status_toast.add_theme_font_size_override(&"font_size", 12)
	_status_toast.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_status_toast.offset_right = -12.0
	_status_toast.offset_bottom = -12.0
	_status_toast.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_status_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_canvas.get_parent().add_child(_status_toast)
	_toast_timer = Timer.new()
	_toast_timer.wait_time = 4.0
	_toast_timer.one_shot = true
	_toast_timer.timeout.connect(func() -> void:
		if _status_toast != null:
			_status_toast.visible = false
	)
	add_child(_toast_timer)


## Shows a transient status message toast at bottom-right of the canvas.
func _show_status_toast(msg: String) -> void:
	if _status_toast == null:
		return
	_status_toast.text = msg
	_status_toast.visible = true
	if _toast_timer != null:
		_toast_timer.start()


## Builds the compact AcceptDialog for adding web link references.
func _build_link_dialog() -> void:
	_link_dialog = AcceptDialog.new()
	_link_dialog.title = _loc_t("ref_add_link_dialog_title", "Add Web Link Reference")
	_link_dialog.size = Vector2i(420, 230)
	_link_dialog.confirmed.connect(_on_link_dialog_confirmed)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 6)
	_link_dialog.add_child(vbox)

	var title_lbl: Label = Label.new()
	title_lbl.text = _loc_t("ref_link_title_lbl", "Title")
	vbox.add_child(title_lbl)
	_link_title_edit = LineEdit.new()
	_link_title_edit.placeholder_text = Loc.t("ref_link_title_ph")
	vbox.add_child(_link_title_edit)

	var url_lbl: Label = Label.new()
	url_lbl.text = _loc_t("ref_link_url_lbl", "URL")
	vbox.add_child(url_lbl)
	_link_url_edit = LineEdit.new()
	_link_url_edit.placeholder_text = "https://..."
	vbox.add_child(_link_url_edit)

	var notes_lbl: Label = Label.new()
	notes_lbl.text = _loc_t("ref_link_notes_lbl", "Notes")
	vbox.add_child(notes_lbl)
	_link_notes_edit = LineEdit.new()
	_link_notes_edit.placeholder_text = Loc.t("ref_short_note_ph")
	vbox.add_child(_link_notes_edit)

	_link_err_lbl = Label.new()
	_link_err_lbl.visible = false
	_link_err_lbl.add_theme_color_override(&"font_color", Color(0.97, 0.44, 0.44, 1.0))
	_link_err_lbl.add_theme_font_size_override(&"font_size", 12)
	vbox.add_child(_link_err_lbl)
	add_child(_link_dialog)


## Opens the compact `+ Add Link` dialog reset to empty fields.
func _on_add_link_pressed() -> void:
	if _link_dialog == null:
		return
	_link_title_edit.text = ""
	_link_url_edit.text = ""
	_link_notes_edit.text = ""
	_link_err_lbl.visible = false
	FocusLifecycleCls.open_modal(_link_dialog, _link_url_edit, _add_link_btn)


## Validates URL and saves a new web link entry into the active chapter.
func _on_link_dialog_confirmed() -> void:
	var raw_url: String = _link_url_edit.text.strip_edges()
	if not SafeLauncherCls.is_valid_web_url(raw_url):
		_link_err_lbl.text = _loc_t(
			"ref_link_invalid_url", "Enter a valid http:// or https:// URL."
		)
		_link_err_lbl.visible = true
		UIFeedbackCls.popup_clamped(_link_dialog, Vector2i(420, 230))
		return
	var ch_id: String = str(ProjectSchemaCls.get_active_chapter(_project).get("id", ""))
	if ch_id.is_empty():
		return
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return
	var title_val: String = _link_title_edit.text.strip_edges()
	if title_val.is_empty():
		title_val = raw_url
	var kind: String = detect_link_kind(raw_url)
	var rb: Dictionary = _get_ref_board(ch)
	var links_var: Variant = rb.get("links")
	var links: Array = links_var if links_var is Array else []
	rb["links"] = links
	links.append({
		"id": _next_uid("lnk"),
		"title": title_val,
		"url": raw_url,
		"kind": kind,
		"notes": _link_notes_edit.text.strip_edges()
	})
	_save_project("Ref Board: Add Link")
	_rebuild_media_list()


## Builds one sidebar row for a web link reference with badge, open, copy, and delete.
func _build_link_row(
	ch_id: String, ch_tag: String, lk: Dictionary, show_tag: bool
) -> PanelContainer:
	var l_id: String = str(lk.get("id", ""))
	var raw_url: String = str(lk.get("url", ""))
	var kind: String = str(lk.get("kind", detect_link_kind(raw_url)))
	var title: String = str(lk.get("title", raw_url))
	var notes: String = str(lk.get("notes", ""))
	var info: Dictionary = _link_badge_info(kind)
	var badge_bg: Color = info.get("color", BADGE_WEB_BG)

	var row_panel: PanelContainer = PanelContainer.new()
	row_panel.add_theme_stylebox_override(
		&"panel", ThemeBuilderCls.make_flat_box(
			ThemeBuilderCls.BG_BASE, ThemeBuilderCls.BORDER, 4, 6, 6
		)
	)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 4)
	row_panel.add_child(vbox)

	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 4)
	vbox.add_child(top)

	var badge: Label = Label.new()
	badge.text = str(info.get("label", "Web"))
	badge.add_theme_stylebox_override(
		&"normal", ThemeBuilderCls.make_flat_box(badge_bg, badge_bg, 3, 5, 1)
	)
	badge.add_theme_font_size_override(&"font_size", 12)
	badge.add_theme_color_override(&"font_color", Color.WHITE)
	top.add_child(badge)

	var title_btn: Button = Button.new()
	title_btn.text = title
	title_btn.tooltip_text = raw_url
	title_btn.disabled = not SafeLauncherCls.is_valid_web_url(raw_url)
	title_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_btn.clip_text = true
	title_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_btn.add_theme_font_size_override(&"font_size", 12)
	title_btn.pressed.connect(func() -> void: SafeLauncherCls.open_web_url(raw_url))
	top.add_child(title_btn)

	if show_tag:
		var pill: Label = Label.new()
		pill.text = ch_tag
		pill.add_theme_stylebox_override(
			&"normal", ThemeBuilderCls.make_flat_box(
				Color(0.18, 0.28, 0.48, 0.9), ThemeBuilderCls.ACCENT, 3, 4, 1
			)
		)
		pill.add_theme_font_size_override(&"font_size", 12)
		pill.add_theme_color_override(&"font_color", Color.WHITE)
		top.add_child(pill)

	var copy_btn: Button = Button.new()
	copy_btn.text = "⧉"
	copy_btn.custom_minimum_size = Vector2(24.0, 22.0)
	copy_btn.tooltip_text = _loc_t("ref_link_copy_tip", "Copy URL")
	copy_btn.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(raw_url)
		_show_status_toast(_loc_t("ref_link_copied", "URL copied"))
	)
	top.add_child(copy_btn)

	var del_btn: Button = Button.new()
	del_btn.text = "✕"
	del_btn.custom_minimum_size = Vector2(24.0, 22.0)
	del_btn.tooltip_text = Loc.t("delete_btn")
	RefImageCardCls.apply_delete_style(del_btn)
	del_btn.pressed.connect(func() -> void: _on_link_deleted(ch_id, l_id))
	top.add_child(del_btn)

	if not notes.is_empty():
		var note_lbl: Label = Label.new()
		note_lbl.text = notes
		note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note_lbl.add_theme_color_override(&"font_color", ThemeBuilderCls.TEXT_MUTED)
		note_lbl.add_theme_font_size_override(&"font_size", 11)
		vbox.add_child(note_lbl)
	return row_panel


## Deletes a web link entry from the owning chapter and refreshes the sidebar.
func _on_link_deleted(ch_id: String, link_id: String) -> void:
	var ch: Dictionary = _find_chapter(ch_id)
	if ch.is_empty():
		return
	var rb: Dictionary = _get_ref_board(ch)
	var links_var: Variant = rb.get("links")
	if not (links_var is Array):
		return
	var links: Array = links_var
	for i: int in range(links.size() - 1, -1, -1):
		var item_var: Variant = links[i]
		if item_var is Dictionary and str((item_var as Dictionary).get("id", "")) == link_id:
			links.remove_at(i)
			_save_project("Ref Board: Delete Link")
			_rebuild_media_list()
			return


## Scans active chapter (or all chapters) for missing/external media and queues copies.
func _on_rescan_copy_pressed() -> void:
	if _project.is_empty():
		return
	var pid: String = DataStore.active_project_id
	var copied: int = 0
	var missing: Array[Dictionary] = []
	var chapters: Array = (
		_get_chapters() if _all_chapters_mode
		else [ProjectSchemaCls.get_active_chapter(_project)]
	)
	var project_media_prefix: String = "%s/%s/" % [DataStore.PROJECT_MEDIA_DIR, pid]
	for ch_var: Variant in chapters:
		if not (ch_var is Dictionary):
			continue
		var ch: Dictionary = ch_var
		var ch_id: String = str(ch.get("id", ""))
		var rb: Dictionary = _get_ref_board(ch)
		for spec: Array in [["images", "image"], ["media_refs", "media"]]:
			var list_key: String = str(spec[0])
			var item_kind: String = str(spec[1])
			var list_var: Variant = rb.get(list_key)
			if not (list_var is Array):
				continue
			for item_var: Variant in (list_var as Array):
				if not (item_var is Dictionary):
					continue
				var d: Dictionary = item_var
				var raw_path: String = str(d.get("path", "")).strip_edges()
				if raw_path.is_empty():
					continue
				if raw_path.begins_with(project_media_prefix):
					var local_abs: String = ProjectSettings.globalize_path(raw_path)
					if FileAccess.file_exists(local_abs):
						continue
				var abs_path: String = ProjectSettings.globalize_path(raw_path)
				if FileAccess.file_exists(abs_path):
					var res: Dictionary = _media_loader.queue_project_media_copy(
						raw_path, pid, DataStore.PROJECT_MEDIA_DIR, ch_id,
						str(d.get("id", "")), item_kind
					)
					if bool(res.get("queued", false)):
						copied += 1
						set_process(true)
				else:
					missing.append({
						"ch_id": ch_id,
						"item_id": str(d.get("id", "")),
						"item_kind": item_kind,
						"dict": d,
						"filename": raw_path.get_file()
					})
	if not missing.is_empty():
		_pending_rescan_copied = copied
		_pending_rescan_missing = missing
		FocusLifecycleCls.open_modal(_rescan_dir_dialog, null, _rescan_copy_btn)
		return
	var fmt: String = _loc_t("ref_rescan_status_fmt", "Copied %d, Re-linked %d, Missing %d")
	_show_status_toast(fmt % [copied, 0, 0])


## Re-links missing media files by filename inside the user-selected search folder.
func _on_rescan_dir_selected(dir_path: String) -> void:
	var pid: String = DataStore.active_project_id
	var copied: int = _pending_rescan_copied
	var relinked: int = 0
	var still_missing: int = 0
	var index_map: Dictionary = _index_folder_by_filename(dir_path)
	for entry: Dictionary in _pending_rescan_missing:
		var fname: String = str(entry.get("filename", "")).to_lower()
		if not index_map.has(fname):
			still_missing += 1
			continue
		var found_abs: String = str(index_map.get(fname, ""))
		var d: Dictionary = entry.get("dict")
		d["path"] = found_abs
		relinked += 1
		var res: Dictionary = _media_loader.queue_project_media_copy(
			found_abs, pid, DataStore.PROJECT_MEDIA_DIR,
			str(entry.get("ch_id", "")), str(entry.get("item_id", "")),
			str(entry.get("item_kind", "image"))
		)
		if bool(res.get("queued", false)):
			copied += 1
			set_process(true)
	_pending_rescan_copied = 0
	_pending_rescan_missing.clear()
	if relinked > 0:
		_save_project("Ref Board: Rescan & Re-link")
		_rebuild_canvas(false)
		_rebuild_media_list()
	var fmt: String = _loc_t("ref_rescan_status_fmt", "Copied %d, Re-linked %d, Missing %d")
	_show_status_toast(fmt % [copied, relinked, still_missing])


## Recursively indexes files inside `root_dir` keyed by lowercase filename.
static func _index_folder_by_filename(root_dir: String) -> Dictionary:
	var out: Dictionary = {}
	var stack: Array[String] = [root_dir]
	while not stack.is_empty():
		var cur: String = stack.pop_back()
		var da: DirAccess = DirAccess.open(cur)
		if da == null:
			continue
		da.list_dir_begin()
		var entry: String = da.get_next()
		while not entry.is_empty():
			if entry != "." and entry != "..":
				var full: String = cur.path_join(entry)
				if da.current_is_dir():
					stack.append(full)
				else:
					var key: String = entry.to_lower()
					if not out.has(key):
						out[key] = full
			entry = da.get_next()
		da.list_dir_end()
	return out
