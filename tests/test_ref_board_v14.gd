## Headless verification suite for KGB Agent v1.4 Reference Board features.
extends SceneTree

const SafeLauncherCls = preload("res://scripts/data/safe_launcher.gd")
const ProjectSchemaCls = preload("res://scripts/data/project_schema.gd")
const RefImageCardCls = preload("res://scripts/ui/ref_image_card.gd")
const RefNoteCardCls = preload("res://scripts/ui/ref_note_card.gd")

var _tab_script: GDScript = null

var _started: bool = false
var _passes: int = 0
var _failures: int = 0


func _process(_delta: float) -> bool:
	if _started:
		return false
	_started = true
	_run_suite()
	return false


func _run_suite() -> void:
	print("=== Ref Board v1.4 Checks ===")
	_tab_script = ResourceLoader.load("res://scripts/tabs/ref_board_tab.gd") as GDScript
	_test_external_paths_and_security()
	_test_user_media_directory_validation()
	_test_link_kind_detection()
	_test_links_and_notes_persistence()
	_test_image_card_right_click_signal()
	_test_note_card_behavior()
	_test_align_and_tidy_math()
	_test_tab_controls_and_margins()
	print("=== Ref Board v1.4 Summary: %d passed, %d failed ===" % [_passes, _failures])
	quit(0 if _failures == 0 else 1)


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("[PASS] %s" % label)
	else:
		_failures += 1
		printerr("[FAIL] %s" % label)


func _test_external_paths_and_security() -> void:
	var ext_img: String = "/home/dkd/Downloads/Tunnel Vision/concept_01.png"
	_check(
		SafeLauncherCls.is_valid_media_path(ext_img, SafeLauncherCls.IMAGE_EXTS, false, true),
		"External PNG path allowed when allow_outside_media_dir=true"
	)
	_check(
		not SafeLauncherCls.is_valid_media_path(ext_img, SafeLauncherCls.IMAGE_EXTS, false, false),
		"External PNG path still rejected when allow_outside_media_dir=false"
	)
	var card: PanelContainer = RefImageCardCls.new()
	root.add_child(card)
	card.call(
		&"setup", "ch_1", "img_ext", ext_img, "Concept 01",
		Vector2.ZERO, Vector2(200.0, 150.0), func() -> float: return 1.0
	)
	_check(
		not bool(card.call(&"is_missing_state"))
		and str(card.call(&"get_resolved_abs_path")) == ext_img,
		"RefImageCard accepts external PNG path without marking missing"
	)
	card.queue_free()
	_check(
		not SafeLauncherCls.open_media_file(
			"/home/dkd/Downloads/evil.svg", SafeLauncherCls.IMAGE_EXTS, true
		),
		"Blocked active format (.svg) rejected from external open"
	)
	_check(
		not SafeLauncherCls.is_valid_media_path(
			"/home/dkd/Downloads/page.html", SafeLauncherCls.IMAGE_EXTS, false, true
		),
		"Non-image active format (.html) rejected even with allow_outside_media_dir=true"
	)
	_check(
		not SafeLauncherCls.is_valid_media_path(
			"/home/dkd/../secret.png", SafeLauncherCls.IMAGE_EXTS, false, true
		),
		"Dot-dot traversal rejected even with allow_outside_media_dir=true"
	)
	_check(
		not SafeLauncherCls.is_valid_media_path(
			"file:///home/dkd/Downloads/a.png", SafeLauncherCls.IMAGE_EXTS, false, true
		),
		"Disallowed file:// URI scheme rejected even with allow_outside_media_dir=true"
	)


func _test_user_media_directory_validation() -> void:
	var media_dir: String = "user://projects_media/safe_project_123/"
	var abs_dir: String = SafeLauncherCls.validate_user_directory(media_dir)
	_check(
		not abs_dir.is_empty() and abs_dir.ends_with("projects_media/safe_project_123"),
		"validate_user_directory accepts user://projects_media/<safe_project_id>/"
	)
	_check(
		SafeLauncherCls.validate_user_directory("user://projects_media/../escape").is_empty(),
		"validate_user_directory rejects .. traversal"
	)


func _test_link_kind_detection() -> void:
	_check(
		str(_tab_script.call(
			&"detect_link_kind", "https://docs.google.com/spreadsheets/d/abc123/edit"
		)) == "sheets",
		"detect_link_kind identifies Google Sheets"
	)
	_check(
		str(_tab_script.call(
			&"detect_link_kind", "https://docs.google.com/document/d/abc123/edit"
		)) == "docs",
		"detect_link_kind identifies Google Docs"
	)
	_check(
		str(_tab_script.call(
			&"detect_link_kind", "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
		)) == "youtube"
		and str(_tab_script.call(
			&"detect_link_kind", "https://youtu.be/dQw4w9WgXcQ"
		)) == "youtube",
		"detect_link_kind identifies YouTube links"
	)
	_check(
		str(_tab_script.call(&"detect_link_kind", "https://github.com/org/repo")) == "github",
		"detect_link_kind identifies GitHub"
	)
	_check(
		str(_tab_script.call(&"detect_link_kind", "https://miro.com/app/board/123")) == "miro",
		"detect_link_kind identifies Miro"
	)
	_check(
		str(_tab_script.call(&"detect_link_kind", "https://example.com/wiki")) == "web",
		"detect_link_kind falls back to web"
	)


func _test_links_and_notes_persistence() -> void:
	var proj: Dictionary = ProjectSchemaCls.create_game_project(
		"proj_v14", "V14 Test", "Ch 1", 1, 2, 2, ""
	)
	var ch0: Dictionary = (proj["chapters"] as Array)[0]
	var rb: Dictionary = ch0["ref_board"]
	rb["links"] = [{
		"id": "lnk_1",
		"title": "Design Sheet",
		"url": "https://docs.google.com/spreadsheets/d/xyz",
		"kind": "sheets",
		"notes": "Balance table"
	}]
	rb["notes"] = [{
		"id": "note_1",
		"title": "Lighting",
		"body": "Keep shadows cool.",
		"x": 120.0,
		"y": 80.0,
		"w": 260.0,
		"h": 180.0,
		"color": "#34D399"
	}]
	var norm: Dictionary = ProjectSchemaCls.normalize_project(proj)
	var nch0: Dictionary = (norm["chapters"] as Array)[0]
	var nrb: Dictionary = nch0["ref_board"]
	var links: Array = nrb.get("links", [])
	var notes: Array = nrb.get("notes", [])
	_check(
		links.size() == 1 and str((links[0] as Dictionary).get("kind", "")) == "sheets",
		"ProjectSchema preserves ref_board.links entry"
	)
	_check(
		notes.size() == 1 and str((notes[0] as Dictionary).get("body", "")) == "Keep shadows cool.",
		"ProjectSchema preserves ref_board.notes entry"
	)


func _test_image_card_right_click_signal() -> void:
	var card: PanelContainer = RefImageCardCls.new()
	root.add_child(card)
	card.call(
		&"setup", "ch_1", "img_rc", "/home/dkd/Downloads/a.png", "A",
		Vector2(100.0, 200.0), Vector2(220.0, 160.0), func() -> float: return 1.0
	)
	card.call(&"hydrate_ui")
	var clicked_args: Array = []
	var ctx_args: Array = []
	card.connect(&"card_clicked", func(cid: String, sh: bool, ct: bool) -> void:
		clicked_args.append([cid, sh, ct])
	)
	card.connect(&"card_context_menu_requested", func(cid: String, wpos: Vector2) -> void:
		ctx_args.append([cid, wpos])
	)
	var mb: InputEventMouseButton = InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_RIGHT
	mb.pressed = true
	mb.position = Vector2(30.0, 40.0)
	card.call(&"_on_body_gui_input", mb)
	_check(
		clicked_args.size() == 1 and str(clicked_args[0][0]) == "img_rc"
		and not bool(clicked_args[0][1]) and not bool(clicked_args[0][2]),
		"Right-click on unselected RefImageCard emits card_clicked(id, false, false)"
	)
	_check(
		ctx_args.size() == 1 and ctx_args[0][1] == Vector2(130.0, 240.0),
		"Right-click on RefImageCard emits card_context_menu_requested at world pos"
	)
	card.queue_free()


func _test_note_card_behavior() -> void:
	var note: PanelContainer = RefNoteCardCls.new()
	root.add_child(note)
	note.call(
		&"setup", "ch_1",
		{"id": "n1", "title": "Todo", "body": "Fix lighting", "x": 10.0, "y": 20.0,
		"w": 240.0, "h": 160.0, "color": "#FBBF24"},
		Vector2.ZERO, func() -> float: return 1.0
	)
	var changed_hits: Array[int] = [0]
	note.connect(&"note_changed", func(_ch: String, _id: String, _d: Dictionary) -> void:
		changed_hits[0] += 1
	)
	note.call(&"cycle_color", true)
	var data: Dictionary = note.call(&"to_data", Vector2.ZERO)
	_check(
		str(data.get("color", "")) == "#34D399" and changed_hits[0] == 1,
		"RefNoteCard.cycle_color advances swatch palette and emits note_changed"
	)
	note.queue_free()


func _test_align_and_tidy_math() -> void:
	var rects: Array[Rect2] = [
		Rect2(50.0, 40.0, 100.0, 80.0),
		Rect2(120.0, 20.0, 120.0, 100.0),
		Rect2(300.0, 90.0, 80.0, 60.0)
	]
	var row_pos: Array[Vector2] = _tab_script.call(&"compute_align_row_positions", rects, 16.0)
	_check(
		row_pos.size() == 3
		and row_pos[0] == Vector2(50.0, 20.0)
		and row_pos[1] == Vector2(166.0, 20.0)
		and row_pos[2] == Vector2(302.0, 20.0),
		"compute_align_row_positions aligns horizontally with 16px gaps"
	)
	var grid_pos: Array[Vector2] = _tab_script.call(&"compute_tidy_grid_positions", rects, 16.0)
	_check(
		grid_pos.size() == 3
		and grid_pos[0] == Vector2(50.0, 20.0)
		and grid_pos[1] == Vector2(166.0, 20.0)
		and grid_pos[2] == Vector2(50.0, 136.0),
		"compute_tidy_grid_positions lays out ceil(sqrt(N)) columns with 16px gaps"
	)


func _test_tab_controls_and_margins() -> void:
	var scene_res: Resource = ResourceLoader.load("res://scenes/tabs/ref_board_tab.tscn")
	var tab: Control = (scene_res as PackedScene).instantiate() as Control
	root.add_child(tab)
	_check(
		tab.get_theme_constant(&"margin_left") == 4
		and tab.get_theme_constant(&"margin_top") == 2
		and tab.get_theme_constant(&"margin_right") == 4
		and tab.get_theme_constant(&"margin_bottom") == 4,
		"RefBoardTab root MarginContainer padding is 4 (top 2)"
	)
	var grp_btn: Button = tab.get_node_or_null("RootVBox/Toolbar/Margin/HBox/GroupSelectedBtn")
	var note_btn: Button = tab.get_node_or_null("RootVBox/Toolbar/Margin/HBox/AddNoteBtn")
	var rescan_btn: Button = tab.get_node_or_null("RootVBox/Toolbar/Margin/HBox/RescanCopyBtn")
	var links_btn: Button = tab.get_node_or_null(
		"RootVBox/MainSplit/MediaSidebar/SidebarVBox/FilterRow/LinksBtn"
	)
	var add_link_btn: Button = tab.get_node_or_null(
		"RootVBox/MainSplit/MediaSidebar/SidebarVBox/AddRow/AddLinkBtn"
	)
	_check(
		grp_btn != null and grp_btn.disabled
		and note_btn != null and rescan_btn != null
		and links_btn != null and add_link_btn != null,
		"Toolbar and sidebar v1.4 buttons exist with GroupSelectedBtn initially disabled"
	)
	tab.queue_free()
